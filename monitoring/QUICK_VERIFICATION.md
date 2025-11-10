# Quick Verification Guide

## ✅ What's Working

1. **Prometheus is deployed and running** ✅
2. **Grafana is deployed and running** ✅
3. **Services are running** ✅
4. **Prometheus annotations are configured** ✅
5. **Ingress is configured** ✅

## ❌ What's Missing (Expected)

1. **Services don't have `/metrics` endpoint yet** ❌
   - This requires code changes in your service projects
   - You need to integrate the Prometheus client library

2. **No custom metrics are being exposed** ❌
   - `orders_total`
   - `seat_reservations_failed`
   - `payments_failed_total`

## 🔍 How to Verify Current Setup

### Step 1: Check Prometheus Targets

1. Port forward Prometheus:
   ```powershell
   kubectl port-forward -n ticketing svc/prometheus 9090:9090
   ```

2. Open browser: http://localhost:9090

3. Go to **Status → Targets**

4. You should see:
   - `catalog-service` - Will show as **DOWN** (expected - no `/metrics` endpoint)
   - `order-service` - Will show as **DOWN** (expected - no `/metrics` endpoint)

5. Click on a target to see the error:
   - Error: `Get "http://10.244.0.44:8080/metrics": dial tcp 10.244.0.44:8080: connect: connection refused` or `404 Not Found`
   - This confirms Prometheus is trying to scrape, but the endpoint doesn't exist

### Step 2: Check Grafana Dashboard

1. Port forward Grafana:
   ```powershell
   kubectl port-forward -n ticketing svc/grafana 3000:3000
   ```

2. Open browser: http://localhost:3000
   - Login: **admin** / **admin**

3. Go to **Dashboards → Browse**

4. You should see: **"Ticketing System - Observability Dashboard"**

5. Open the dashboard - it will show **"No data"** (expected)

### Step 3: Verify Service Health Endpoints

The services DO have health endpoints (these work):

```powershell
# Port forward
kubectl port-forward -n ticketing svc/order-service 8080:8080

# Test health endpoint (this works)
Invoke-WebRequest -Uri "http://localhost:8080/health/live"

# Test metrics endpoint (this fails - expected)
Invoke-WebRequest -Uri "http://localhost:8080/metrics"
# Result: 404 Not Found
```

## 📊 What You'll See After Integration

Once you integrate the Prometheus client library:

### In Prometheus UI:

1. **Status → Targets**:
   - Services will show as **UP** ✅
   - Last scrape time will be recent
   - No errors

2. **Graph** tab - You can query:
   ```
   orders_total
   seat_reservations_failed
   payments_failed_total
   http_requests_total
   ```

### In Grafana:

1. **Dashboard will show data**:
   - Orders Total counter with numbers
   - Failed reservations counter
   - Failed payments counter
   - Graphs with actual data points
   - HTTP request rates
   - Latency percentiles

## 🚀 Next Steps to See Metrics

### Option 1: Integrate Prometheus in Your Services (Recommended)

Follow the guide: `monitoring/INTEGRATION_GUIDE.md`

**Quick summary:**
1. Add NuGet packages to your service projects:
   ```bash
   dotnet add package prometheus-net.AspNetCore
   ```

2. Update `Program.cs`:
   ```csharp
   using Prometheus;
   
   // Add this
   app.UseHttpMetrics();
   app.MapMetrics();
   ```

3. Rebuild and redeploy:
   ```bash
   docker build -t phani1269/orderservice:latest .
   docker push phani1269/orderservice:latest
   kubectl rollout restart deployment/order-service -n ticketing
   ```

### Option 2: Quick Test with Mock Metrics

If you want to test the setup quickly without modifying your services, you can create a simple test pod that exposes metrics:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: test-metrics
  namespace: ticketing
spec:
  replicas: 1
  selector:
    matchLabels:
      app: test-metrics
  template:
    metadata:
      labels:
        app: test-metrics
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "8080"
        prometheus.io/path: "/metrics"
    spec:
      containers:
      - name: test
        image: nginx/nginx-prometheus-exporter:0.11.0
        ports:
        - containerPort: 9113
```

## 📝 Summary

**Current State:**
- ✅ Monitoring infrastructure is ready
- ✅ Prometheus is configured to scrape
- ✅ Grafana dashboard is configured
- ❌ Services need code changes to expose metrics

**To see metrics:**
- Follow `monitoring/INTEGRATION_GUIDE.md`
- Integrate Prometheus client library in your services
- Rebuild and redeploy services

The setup is correct - you just need to add the metrics endpoints to your services!

