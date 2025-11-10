# Prometheus Metrics & Structured Logging Integration Guide

This guide explains how to integrate Prometheus metrics and structured logging with correlation IDs into your .NET services.

## Prerequisites

- .NET 6.0 or later
- Access to your service source code

## Part 1: Prometheus Metrics Integration

### Step 1: Install Required NuGet Packages

Add the following packages to your `.csproj` file:

```xml
<PackageReference Include="prometheus-net.AspNetCore" Version="8.2.1" />
<PackageReference Include="prometheus-net.SystemMetrics" Version="2.1.0" />
```

Or via CLI:
```bash
dotnet add package prometheus-net.AspNetCore
dotnet add package prometheus-net.SystemMetrics
```

### Step 2: Configure Prometheus in Program.cs (or Startup.cs)

#### For .NET 6+ (Minimal API):

```csharp
using Prometheus;

var builder = WebApplication.CreateBuilder(args);

// Add services
builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// Configure Prometheus
builder.Services.AddHealthChecks();

var app = builder.Build();

// Configure the HTTP request pipeline
app.UseRouting();

// Prometheus HTTP metrics middleware (must be before UseEndpoints)
app.UseHttpMetrics();

// Map Prometheus metrics endpoint
app.MapMetrics();

// Map health checks
app.MapHealthChecks("/health/ready");
app.MapHealthChecks("/health/live");

app.MapControllers();
app.Run();
```

#### For .NET Core 3.1 / .NET 5 (Startup.cs):

```csharp
using Prometheus;

public void ConfigureServices(IServiceCollection services)
{
    services.AddControllers();
    services.AddHealthChecks();
}

public void Configure(IApplicationBuilder app, IWebHostEnvironment env)
{
    app.UseRouting();
    
    // Prometheus HTTP metrics middleware
    app.UseHttpMetrics();
    
    app.UseEndpoints(endpoints =>
    {
        endpoints.MapControllers();
        endpoints.MapMetrics(); // Prometheus metrics endpoint
        endpoints.MapHealthChecks("/health/ready");
        endpoints.MapHealthChecks("/health/live");
    });
}
```

### Step 3: Implement Custom Metrics

Create a metrics class to define your custom metrics:

```csharp
using Prometheus;

namespace YourService.Metrics
{
    public static class TicketingMetrics
    {
        // Counter for total orders
        public static readonly Counter OrdersTotal = Metrics
            .CreateCounter(
                "orders_total",
                "Total number of orders created",
                new CounterConfiguration
                {
                    LabelNames = new[] { "service", "status" }
                });

        // Counter for failed seat reservations
        public static readonly Counter SeatReservationsFailed = Metrics
            .CreateCounter(
                "seat_reservations_failed",
                "Total number of failed seat reservations",
                new CounterConfiguration
                {
                    LabelNames = new[] { "service", "reason" }
                });

        // Counter for failed payments
        public static readonly Counter PaymentsFailedTotal = Metrics
            .CreateCounter(
                "payments_failed_total",
                "Total number of failed payments",
                new CounterConfiguration
                {
                    LabelNames = new[] { "service", "payment_method", "reason" }
                });

        // Histogram for HTTP request duration (for latency metrics)
        public static readonly Histogram HttpRequestDuration = Metrics
            .CreateHistogram(
                "http_request_duration_seconds",
                "HTTP request duration in seconds",
                new HistogramConfiguration
                {
                    LabelNames = new[] { "method", "endpoint", "status_code" },
                    Buckets = Histogram.ExponentialBuckets(0.001, 2, 16) // 1ms to 32s
                });
    }
}
```

### Step 4: Use Metrics in Your Controllers/Services

#### Order Service Example:

```csharp
using Microsoft.AspNetCore.Mvc;
using YourService.Metrics;
using Prometheus;

namespace YourService.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class OrdersController : ControllerBase
    {
        private readonly ILogger<OrdersController> _logger;
        private static readonly Counter OrdersCounter = Metrics
            .CreateCounter("orders_total", "Total orders", new[] { "service", "status" });

        public OrdersController(ILogger<OrdersController> logger)
        {
            _logger = logger;
        }

        [HttpPost]
        public async Task<IActionResult> CreateOrder([FromBody] CreateOrderRequest request)
        {
            using var timer = TicketingMetrics.HttpRequestDuration
                .WithLabels(HttpContext.Request.Method, "/api/orders", "200")
                .NewTimer();

            try
            {
                // Your order creation logic here
                var order = await _orderService.CreateOrderAsync(request);

                // Increment orders counter
                TicketingMetrics.OrdersTotal
                    .WithLabels("order-service", "success")
                    .Inc();

                _logger.LogInformation("Order created successfully: {OrderId}", order.Id);
                
                return Ok(order);
            }
            catch (Exception ex)
            {
                TicketingMetrics.OrdersTotal
                    .WithLabels("order-service", "failed")
                    .Inc();

                _logger.LogError(ex, "Failed to create order");
                throw;
            }
        }
    }
}
```

#### Seat Reservation Service Example:

```csharp
public async Task<bool> ReserveSeatAsync(string seatId, string orderId)
{
    try
    {
        // Your reservation logic
        var reserved = await _seatingService.ReserveSeat(seatId, orderId);
        
        if (!reserved)
        {
            TicketingMetrics.SeatReservationsFailed
                .WithLabels("seating-service", "seat_unavailable")
                .Inc();
        }
        
        return reserved;
    }
    catch (Exception ex)
    {
        TicketingMetrics.SeatReservationsFailed
            .WithLabels("seating-service", "error")
            .Inc();
        
        throw;
    }
}
```

#### Payment Service Example:

```csharp
public async Task<PaymentResult> ProcessPaymentAsync(PaymentRequest request)
{
    try
    {
        // Your payment processing logic
        var result = await _paymentService.ProcessPayment(request);
        
        if (!result.Success)
        {
            TicketingMetrics.PaymentsFailedTotal
                .WithLabels("payment-service", request.PaymentMethod, result.FailureReason)
                .Inc();
        }
        
        return result;
    }
    catch (Exception ex)
    {
        TicketingMetrics.PaymentsFailedTotal
            .WithLabels("payment-service", request.PaymentMethod, "exception")
            .Inc();
        
        throw;
    }
}
```

### Step 5: Verify Metrics Endpoint

After deploying, verify the metrics endpoint is accessible:

```bash
curl http://catalog-service.ticketing.svc.cluster.local:8080/metrics
curl http://order-service.ticketing.svc.cluster.local:8080/metrics
```

You should see output like:
```
# HELP orders_total Total number of orders created
# TYPE orders_total counter
orders_total{service="order-service",status="success"} 42
orders_total{service="order-service",status="failed"} 3

# HELP seat_reservations_failed Total number of failed seat reservations
# TYPE seat_reservations_failed counter
seat_reservations_failed{service="seating-service",reason="seat_unavailable"} 5
```

---

## Part 2: Structured Logging with Correlation IDs

### Step 1: Install Required NuGet Packages

```bash
dotnet add package Serilog.AspNetCore
dotnet add package Serilog.Enrichers.CorrelationId
dotnet add package Serilog.Sinks.Console
dotnet add package Serilog.Sinks.Seq
dotnet add package Serilog.Formatting.Json
```

### Step 2: Configure Serilog in Program.cs

**Option A: Configuration-Based (Recommended - No Code Changes Needed)**

If you use environment variables for Seq configuration (already set in Kubernetes), Serilog will automatically pick them up:

```csharp
using Serilog;
using Serilog.Events;
using Serilog.Formatting.Json;

var builder = WebApplication.CreateBuilder(args);

// Configure Serilog - Seq sink is configured via environment variables
Log.Logger = new LoggerConfiguration()
    .ReadFrom.Configuration(builder.Configuration) // Reads from appsettings.json and environment variables
    .MinimumLevel.Information()
    .MinimumLevel.Override("Microsoft", LogEventLevel.Warning)
    .Enrich.FromLogContext()
    .Enrich.WithCorrelationId()
    .Enrich.WithProperty("ServiceName", "order-service") // Change per service
    .Enrich.WithProperty("Environment", builder.Environment.EnvironmentName)
    .WriteTo.Console(new JsonFormatter())
    .CreateLogger();

builder.Host.UseSerilog();
```

**Environment Variables (Already configured in Kubernetes):**
- `Serilog__WriteTo__1__Name=Seq`
- `Serilog__WriteTo__1__Args__serverUrl=http://seq.ticketing.svc.cluster.local:5341`

**Option B: Programmatic Configuration**

Alternatively, you can configure Seq programmatically:

```csharp
var seqUrl = builder.Configuration["SEQ_URL"] ?? Environment.GetEnvironmentVariable("SEQ_URL") ?? "http://seq:5341";

Log.Logger = new LoggerConfiguration()
    .MinimumLevel.Information()
    .MinimumLevel.Override("Microsoft", LogEventLevel.Warning)
    .Enrich.FromLogContext()
    .Enrich.WithCorrelationId()
    .Enrich.WithProperty("ServiceName", "order-service")
    .Enrich.WithProperty("Environment", builder.Environment.EnvironmentName)
    .WriteTo.Console(new JsonFormatter())
    .WriteTo.Seq(seqUrl)
    .CreateLogger();
```

**Note**: The Kubernetes manifests use Option A (configuration-based) via environment variables, so no code changes are needed if you use `.ReadFrom.Configuration()`.

// Add services
builder.Services.AddControllers();
builder.Services.AddHttpContextAccessor(); // Required for correlation ID

var app = builder.Build();

// Use Serilog request logging
app.UseSerilogRequestLogging(options =>
{
    options.MessageTemplate = "HTTP {RequestMethod} {RequestPath} responded {StatusCode} in {Elapsed:0.0000} ms";
    options.EnrichDiagnosticContext = (diagnosticContext, httpContext) =>
    {
        diagnosticContext.Set("RequestHost", httpContext.Request.Host.Value);
        diagnosticContext.Set("RequestScheme", httpContext.Request.Scheme);
        diagnosticContext.Set("UserAgent", httpContext.Request.Headers["User-Agent"].ToString());
    };
});

app.UseRouting();
app.MapControllers();
app.Run();
```

### Step 3: Add Correlation ID Middleware

Create a middleware class:

```csharp
using System.Diagnostics;

namespace YourService.Middleware
{
    public class CorrelationIdMiddleware
    {
        private readonly RequestDelegate _next;
        private const string CorrelationIdHeader = "X-Correlation-ID";

        public CorrelationIdMiddleware(RequestDelegate next)
        {
            _next = next;
        }

        public async Task InvokeAsync(HttpContext context)
        {
            var correlationId = context.Request.Headers[CorrelationIdHeader].FirstOrDefault()
                ?? context.TraceIdentifier
                ?? Guid.NewGuid().ToString();

            // Add to response headers
            context.Response.Headers[CorrelationIdHeader] = correlationId;

            // Add to log context
            using (LogContext.PushProperty("CorrelationId", correlationId))
            {
                // Add to Activity for distributed tracing
                Activity.Current?.SetTag("correlation.id", correlationId);
                
                await _next(context);
            }
        }
    }
}
```

Register the middleware in `Program.cs`:

```csharp
app.UseMiddleware<CorrelationIdMiddleware>();
```

### Step 4: Use Correlation IDs in Your Code

```csharp
using Serilog;

public class OrderService
{
    private readonly ILogger<OrderService> _logger;
    private readonly IHttpContextAccessor _httpContextAccessor;

    public OrderService(ILogger<OrderService> logger, IHttpContextAccessor httpContextAccessor)
    {
        _logger = logger;
        _httpContextAccessor = httpContextAccessor;
    }

    public async Task<Order> CreateOrderAsync(CreateOrderRequest request)
    {
        var correlationId = _httpContextAccessor.HttpContext?
            .Request.Headers["X-Correlation-ID"].FirstOrDefault() ?? "unknown";

        _logger.LogInformation(
            "Creating order for customer {CustomerId} with correlation ID {CorrelationId}",
            request.CustomerId,
            correlationId);

        try
        {
            // Your order creation logic
            var order = await _repository.CreateOrderAsync(request);

            _logger.LogInformation(
                "Order {OrderId} created successfully. CorrelationId: {CorrelationId}",
                order.Id,
                correlationId);

            return order;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex,
                "Failed to create order for customer {CustomerId}. CorrelationId: {CorrelationId}",
                request.CustomerId,
                correlationId);
            throw;
        }
    }
}
```

### Step 5: Propagate Correlation ID to Downstream Services

When making HTTP calls to other services, include the correlation ID:

```csharp
public class CatalogServiceClient
{
    private readonly HttpClient _httpClient;
    private readonly IHttpContextAccessor _httpContextAccessor;
    private readonly ILogger<CatalogServiceClient> _logger;

    public async Task<CatalogItem> GetItemAsync(string itemId)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, $"/api/items/{itemId}");
        
        // Propagate correlation ID
        var correlationId = _httpContextAccessor.HttpContext?
            .Request.Headers["X-Correlation-ID"].FirstOrDefault();
        
        if (!string.IsNullOrEmpty(correlationId))
        {
            request.Headers.Add("X-Correlation-ID", correlationId);
        }

        _logger.LogInformation(
            "Calling catalog service for item {ItemId} with correlation ID {CorrelationId}",
            itemId,
            correlationId);

        var response = await _httpClient.SendAsync(request);
        // ... handle response
    }
}
```

### Step 6: Configure Seq Sink

The Seq sink is configured via environment variables in Kubernetes. No code changes needed if you use `.ReadFrom.Configuration()`.

**Important**: Make sure you have the `Serilog.Sinks.Seq` package installed:

```bash
dotnet add package Serilog.Sinks.Seq
```

**Environment Variables (Set in Kubernetes):**
- `Serilog__WriteTo__1__Name=Seq` - Configures the second sink (after Console) as Seq
- `Serilog__WriteTo__1__Args__serverUrl=http://seq.ticketing.svc.cluster.local:5341` - Seq server URL

**How it works:**
- Serilog reads configuration from `appsettings.json` and environment variables
- The `__` (double underscore) in environment variables maps to nested configuration
- `WriteTo__1` means the second item in the WriteTo array (index 1, after Console at index 0)
- Serilog automatically instantiates the Seq sink when it sees `Name=Seq`

**No code changes needed** - just ensure your `Program.cs` includes `.ReadFrom.Configuration(builder.Configuration)`

### Step 7: Example Log Output

With structured logging, your logs will be sent to both Console and Seq:

**Console Output:**
```json
{
  "Timestamp": "2024-01-15T10:30:45.123Z",
  "Level": "Information",
  "MessageTemplate": "Creating order for customer {CustomerId} with correlation ID {CorrelationId}",
  "Properties": {
    "CustomerId": "12345",
    "CorrelationId": "550e8400-e29b-41d4-a716-446655440000",
    "ServiceName": "order-service",
    "Environment": "Development",
    "SourceContext": "YourService.OrderService"
  }
}
```

**Seq UI**: Logs will appear in Seq with full search, filtering, and correlation ID tracking capabilities.

---

## Part 3: Testing

### Test Metrics Endpoint

```bash
# Port forward to access service
kubectl port-forward -n ticketing svc/order-service 8080:8080

# Check metrics
curl http://localhost:8080/metrics | grep orders_total
```

### Test Correlation IDs

```bash
# Make a request with correlation ID
curl -H "X-Correlation-ID: test-123" \
     -H "Content-Type: application/json" \
     -X POST http://localhost:8080/api/orders \
     -d '{"customerId": "123", "items": []}'

# Check logs (should include correlation ID)
kubectl logs -n ticketing deployment/order-service | grep "test-123"
```

---

## Part 4: Deployment

After implementing the changes:

1. Rebuild your Docker images
2. Push to your container registry
3. Update the image tags in Kubernetes manifests if needed
4. Redeploy services: `kubectl rollout restart deployment/order-service -n ticketing`

The metrics will automatically be scraped by Prometheus, and logs will be sent to Seq.

---

## Part 5: Viewing Logs in Seq

### Accessing Seq UI

1. **Port forward Seq**:
   ```powershell
   kubectl port-forward -n ticketing svc/seq 5341:5341
   # Or use build script:
   .\buildscripts.ps1 pf seq
   ```

2. **Access via Ingress** (after port-forwarding ingress):
   - http://seq.local:8080

3. **Login**:
   - Username: `admin`
   - Password: `admin`

### Viewing Logs

1. **All Logs**: The main screen shows all logs from all services
2. **Filter by Service**: Use the filter: `ServiceName = 'order-service'`
3. **Filter by Correlation ID**: Use the filter: `CorrelationId = 'your-correlation-id'`
4. **Search**: Use the search bar to find specific log entries
5. **Time Range**: Adjust the time range selector to view historical logs

### Example Queries in Seq

**Filter by Service:**
```
ServiceName = 'order-service'
```

**Filter by Correlation ID:**
```
CorrelationId = '550e8400-e29b-41d4-a716-446655440000'
```

**Filter by Log Level:**
```
@Level = 'Error'
```

**Filter by Multiple Conditions:**
```
ServiceName = 'order-service' and @Level = 'Error'
```

**Search for Specific Text:**
```
Order created successfully
```

### Correlation ID Tracking

With correlation IDs, you can:
1. **Trace a request across services**: Search for a correlation ID to see all logs related to that request
2. **Debug issues**: Follow a request from start to finish across all microservices
3. **Performance analysis**: See how long a request takes across different services

### Verifying Logs Are Being Sent

1. **Check Seq UI**: Open Seq and verify logs are appearing
2. **Check Service Logs**: 
   ```bash
   kubectl logs -n ticketing deployment/order-service | grep -i seq
   ```
   You should see connection messages if Seq is reachable

3. **Test Logging**:
   ```csharp
   _logger.LogInformation("Test log message with CorrelationId: {CorrelationId}", correlationId);
   ```
   This should appear in Seq within seconds

For more details, see `monitoring/SEQ_SETUP.md`.

---

## Additional Resources

- [prometheus-net Documentation](https://github.com/prometheus-net/prometheus-net)
- [Serilog Documentation](https://serilog.net/)
- [Serilog.Sinks.Seq Documentation](https://github.com/serilog/serilog-sinks-seq)
- [Seq Documentation](https://docs.datalust.co/docs)
- [OpenMetrics Format](https://openmetrics.io/)

