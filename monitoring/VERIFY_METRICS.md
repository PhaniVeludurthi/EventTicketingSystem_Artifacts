# Verifying Metrics Setup

## Current Status

The monitoring stack (Prometheus and Grafana) is deployed and running, but **the services haven't been updated yet** to expose metrics. This is expected behavior.

## Why No Metrics Are Showing

1. **Services don't have Prometheus client library integrated yet**
   - The `catalog-service` and `order-service` need code changes
   - They need to expose a `/metrics` endpoint
   - They need to implement the custom metrics

2. **Prometheus is configured but has nothing to scrape**
   - Prometheus is looking for services with `prometheus.io/scrape: "true"` annotation ✅
   - Services have the annotations ✅
   - But services don't have `/metrics` endpoint yet ❌

## How to Verify Current State

### 1. Check if Prometheus is Running

```powershell
# Port forward Prometheus
.\buildscripts.ps1 pf prometheus

# Or manually:
kubectl port-forward -n ticketing svc/prometheus 9090:9090
```

Then open: http://localhost:9090

### 2. Check Prometheus Targets

In Prometheus UI:
- Go to **Status → Targets**
- You should see your services listed
- They will show as **DOWN** or with errors because `/metrics` endpoint doesn't exist yet

### 3. Check if Services Have Metrics Endpoint

```powershell
# Port forward to a service
kubectl port-forward -n ticketing svc/order-service 8080:8080

# Try to access metrics (this will likely fail with 404)
Invoke-WebRequest -Uri "http://localhost:8080/metrics"
```

Expected: **404 Not Found** (because metrics endpoint doesn't exist yet)

### 4. Check Grafana

```powershell
# Port forward Grafana
.\buildscripts.ps1 pf grafana

# Or manually:
kubectl port-forward -n ticketing svc/grafana 3000:3000
```

Then open: http://localhost:3000
- Login: admin/admin
- Go to **Dashboards → Browse**
- You should see "Ticketing System - Observability Dashboard"
- But it will show "No data" because no metrics are being collected yet

## What You'll See After Integration

Once you integrate the Prometheus client library in your services:

### In Prometheus:
- **Status → Targets**: Services will show as **UP**
- **Graph**: You can query metrics like:
  - `orders_total`
  - `seat_reservations_failed`
  - `payments_failed_total`
  - `http_requests_total`

### In Grafana:
- Dashboard will show data
- Panels will display:
  - Orders Total counter
  - Failed reservations
  - Failed payments
  - HTTP request rates
  - Latency graphs
  - Error rates

## Next Steps

To see metrics, you need to:

1. **Follow the Integration Guide**: `monitoring/INTEGRATION_GUIDE.md`
2. **Update your service code**:
   - Add Prometheus NuGet packages
   - Configure Prometheus middleware
   - Implement the 3 required metrics
   - Add structured logging
3. **Rebuild and redeploy**:
   ```bash
   # Rebuild Docker images
   docker build -t phani1269/catalogservice:latest .
   docker build -t phani1269/orderservice:latest .
   
   # Push to registry
   docker push phani1269/catalogservice:latest
   docker push phani1269/orderservice:latest
   
   # Restart deployments
   kubectl rollout restart deployment/catalog-service -n ticketing
   kubectl rollout restart deployment/order-service -n ticketing
   ```

## Quick Test (After Integration)

Once services are updated, test the metrics endpoint:

```powershell
# Port forward
kubectl port-forward -n ticketing svc/order-service 8080:8080

# Check metrics
Invoke-WebRequest -Uri "http://localhost:8080/metrics" | Select-Object -ExpandProperty Content

# You should see output like:
# # HELP orders_total Total number of orders created
# # TYPE orders_total counter
# orders_total{service="order-service",status="success"} 0
```

## Troubleshooting

### Prometheus shows targets as DOWN
- **Cause**: Services don't have `/metrics` endpoint yet
- **Solution**: Integrate Prometheus client library (see Integration Guide)

### Grafana shows "No data"
- **Cause**: No metrics are being collected
- **Solution**: Same as above - integrate the client library

### Dashboard not visible in Grafana
- **Cause**: Dashboard ConfigMap might not be loaded
- **Solution**: 
  ```powershell
  kubectl apply -f monitoring/grafana-dashboard-configmap.yaml
  kubectl rollout restart deployment/grafana -n ticketing
  ```

