# Seq Centralized Logging Setup

## Overview

Seq is a centralized logging service that collects structured logs from all your microservices. It provides:
- **Centralized log aggregation** from all services
- **Correlation ID tracking** across services
- **Powerful search and filtering** capabilities
- **Real-time log streaming**
- **Log retention** (10Gi storage)

## Deployment

Seq is automatically deployed when you run:

```powershell
.\buildscripts.ps1 up
```

This deploys:
- Seq Deployment (with 10Gi PVC for log storage)
- Seq Service (ports 80 for UI, 5341 for ingestion)
- ConfigMap with Seq connection URL
- Ingress route for external access

## Accessing Seq

### Via Ingress (after port-forwarding ingress controller)

```powershell
# Start ingress port-forward
kubectl port-forward -n ingress-nginx service/ingress-nginx-controller 8080:80

# Access Seq
http://seq.local:8080
```

### Via Direct Port-Forward

```powershell
# Port forward Seq UI
kubectl port-forward -n ticketing svc/seq 5341:5341

# Access at
http://localhost:5341
```

### Using Build Script

```powershell
.\buildscripts.ps1 pf seq
```

Then access: http://localhost:5341

## Login Credentials

- **Username**: `admin`
- **Password**: `admin`

⚠️ **Change the password in production!**

## Service Configuration

All services are configured to send logs to Seq via the `SEQ_URL` environment variable:

- **ConfigMap**: `seq-config` contains `SEQ_URL: http://seq.ticketing.svc.cluster.local:5341`
- **Services**: `catalog-service` and `order-service` have `SEQ_URL` injected from ConfigMap
- **Serilog**: Services use `Serilog.Sinks.Seq` to send logs

## Viewing Logs

### 1. All Logs
The main Seq UI shows all logs from all services in real-time.

### 2. Filter by Service
Use the filter bar:
```
ServiceName = 'order-service'
```

Or:
```
ServiceName = 'catalog-service'
```

### 3. Filter by Correlation ID
To trace a request across services:
```
CorrelationId = 'your-correlation-id-here'
```

### 4. Filter by Log Level
```
@Level = 'Error'
@Level = 'Warning'
@Level = 'Information'
```

### 5. Search for Text
Use the search bar to find specific log messages:
```
Order created successfully
Failed to process payment
```

### 6. Complex Queries
Combine multiple conditions:
```
ServiceName = 'order-service' and @Level = 'Error' and CorrelationId = 'abc-123'
```

## Correlation ID Tracking

With correlation IDs, you can:

1. **Trace requests across services**:
   - Search for a correlation ID
   - See all logs from all services for that request
   - Follow the request flow from start to finish

2. **Debug issues**:
   - When an error occurs, note the correlation ID
   - Search for it in Seq to see the full request trace

3. **Performance analysis**:
   - See how long a request takes in each service
   - Identify bottlenecks

## Example: Tracing a Request

1. **Make a request** to your service:
   ```bash
   curl -H "X-Correlation-ID: test-123" \
        -H "Content-Type: application/json" \
        -X POST http://order.local:8080/api/orders \
        -d '{"customerId": "123", "items": []}'
   ```

2. **Search in Seq**:
   ```
   CorrelationId = 'test-123'
   ```

3. **View all logs** related to that request across all services

## Verifying Logs Are Being Sent

### Check if logs appear in Seq:
1. Open Seq UI
2. Make a request to your service
3. Logs should appear within seconds

### Check service logs:
```bash
kubectl logs -n ticketing deployment/order-service | grep -i "seq\|correlation"
```

### Test logging in your service:
```csharp
_logger.LogInformation("Test log with CorrelationId: {CorrelationId}", correlationId);
```

## Storage

- **PVC Size**: 10Gi
- **Retention**: Logs are stored on the PVC
- **Backup**: Consider backing up the PVC for production

## Production Considerations

1. **Change Admin Password**:
   - Login to Seq UI
   - Go to Settings → Users
   - Change the admin password

2. **Increase Storage**:
   - Update `templates/seq.yaml` PVC size
   - Consider log retention policies

3. **Authentication**:
   - Configure API keys for services
   - Set up user accounts

4. **High Availability**:
   - Consider running multiple Seq instances
   - Use external storage (e.g., NFS)

5. **Log Retention**:
   - Configure retention policies in Seq
   - Archive old logs if needed

## Troubleshooting

### Logs not appearing in Seq

1. **Check Seq is running**:
   ```bash
   kubectl get pods -n ticketing -l app=seq
   ```

2. **Check service can reach Seq**:
   ```bash
   kubectl exec -n ticketing deployment/order-service -- curl http://seq.ticketing.svc.cluster.local:5341
   ```

3. **Check SEQ_URL environment variable**:
   ```bash
   kubectl exec -n ticketing deployment/order-service -- env | grep SEQ_URL
   ```

4. **Check service logs**:
   ```bash
   kubectl logs -n ticketing deployment/order-service | grep -i seq
   ```

### Seq pod not starting

1. **Check PVC**:
   ```bash
   kubectl get pvc -n ticketing | grep seq
   ```

2. **Check pod events**:
   ```bash
   kubectl describe pod -n ticketing -l app=seq
   ```

### Connection errors

1. **Verify service DNS**:
   - Services should use: `http://seq.ticketing.svc.cluster.local:5341`
   - Check ConfigMap: `kubectl get configmap seq-config -n ticketing -o yaml`

2. **Check network policies** (if any):
   - Ensure services can reach Seq service

## Integration with Services

All services are configured to send logs to Seq. The configuration is:

1. **Environment Variable**: `SEQ_URL` is injected from ConfigMap
2. **Serilog Configuration**: Services use `.WriteTo.Seq(seqUrl)` 
3. **Automatic**: No code changes needed if environment variable is set

See `monitoring/INTEGRATION_GUIDE.md` for detailed Serilog configuration.

