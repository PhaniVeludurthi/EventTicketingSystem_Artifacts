# Monitoring Stack Setup

This directory contains Kubernetes manifests for deploying Prometheus and Grafana monitoring stack for the Ticketing System.

## Components

### Prometheus
- **Purpose**: Metrics collection and storage
- **Access**: http://prometheus.local:8080 (via Ingress) or `kubectl port-forward svc/prometheus -n ticketing 9090:9090`
- **Storage**: 10Gi PVC for metrics retention (30 days)
- **Scraping**: Automatically scrapes services with `prometheus.io/scrape: "true"` annotation

### Grafana
- **Purpose**: Metrics visualization and dashboards
- **Access**: http://grafana.local:8080 (via Ingress) or `kubectl port-forward svc/grafana -n ticketing 3000:3000`
- **Credentials**: 
  - Username: `admin`
  - Password: `admin` (change in production!)
- **Storage**: 5Gi PVC for dashboard and user data
- **Datasource**: Pre-configured to use Prometheus

## Deployment

### Using Build Script

The monitoring stack is automatically deployed when you run:

```powershell
.\buildscripts.ps1 up
```

This will deploy:
1. Prometheus (with RBAC, ConfigMap, PVC, Deployment, Service)
2. Grafana (with ConfigMaps, Secrets, PVC, Deployment, Service)
3. Grafana Dashboard provisioning

### Manual Deployment

If you need to deploy monitoring separately:

```bash
# Deploy Prometheus
kubectl apply -f monitoring/prometheus-deployment.yaml

# Deploy Grafana
kubectl apply -f monitoring/grafana-deployment.yaml
kubectl apply -f monitoring/grafana-dashboard-provisioning.yaml
kubectl apply -f monitoring/grafana-dashboard-configmap.yaml

# Update Ingress
kubectl apply -f templates/ingress.yaml
```

## Required Metrics

The following metrics must be implemented in your services (see `INTEGRATION_GUIDE.md`):

1. **orders_total** (Counter)
   - Labels: `service`, `status`
   - Description: Total number of orders created

2. **seat_reservations_failed** (Counter)
   - Labels: `service`, `reason`
   - Description: Total number of failed seat reservations

3. **payments_failed_total** (Counter)
   - Labels: `service`, `payment_method`, `reason`
   - Description: Total number of failed payments

## Grafana Dashboard

The dashboard includes:

### Golden Signals
- **Traffic**: Orders rate, HTTP request rate
- **Latency**: HTTP request duration (p50, p95, p99)
- **Errors**: Error rate (4xx, 5xx), failed operations
- **Saturation**: CPU and Memory usage

### Custom Metrics
- Orders Total (stat panel)
- Seat Reservations Failed (stat panel)
- Payments Failed Total (stat panel)
- Orders Total Over Time (graph)
- Failed Operations Breakdown (pie chart)

## Accessing Services

### Via Ingress (after port-forwarding ingress controller)

```bash
# Start ingress port-forward
kubectl port-forward -n ingress-nginx service/ingress-nginx-controller 8080:80

# Access services
http://prometheus.local:8080
http://grafana.local:8080
```

### Via Direct Port-Forward

```bash
# Prometheus
kubectl port-forward -n ticketing svc/prometheus 9090:9090
# Access at http://localhost:9090

# Grafana
kubectl port-forward -n ticketing svc/grafana 3000:3000
# Access at http://localhost:3000
```

### Using Build Script

```powershell
# Port forward Prometheus
.\buildscripts.ps1 pf prometheus

# Port forward Grafana
.\buildscripts.ps1 pf grafana
```

## Verifying Metrics

### Check if Prometheus is scraping your services:

1. Open Prometheus UI: http://prometheus.local:8080
2. Go to Status → Targets
3. You should see your services listed and marked as "UP"

### Query metrics in Prometheus:

```promql
# Total orders
sum(orders_total)

# Failed seat reservations
sum(seat_reservations_failed)

# Failed payments
sum(payments_failed_total)

# Orders by service
sum by (service) (orders_total)
```

### Check metrics endpoint directly:

```bash
# Port forward to a service
kubectl port-forward -n ticketing deployment/order-service 8080:8080

# Query metrics
curl http://localhost:8080/metrics | grep orders_total
```

## Troubleshooting

### Prometheus not scraping services

1. Check service annotations:
   ```bash
   kubectl get svc -n ticketing -o yaml | grep prometheus.io
   kubectl get pods -n ticketing -o yaml | grep prometheus.io
   ```

2. Verify metrics endpoint is accessible:
   ```bash
   kubectl exec -n ticketing deployment/order-service -- curl http://localhost:8080/metrics
   ```

3. Check Prometheus targets:
   - Open Prometheus UI → Status → Targets
   - Look for errors in the target status

### Grafana not showing data

1. Verify Prometheus datasource:
   - Grafana → Configuration → Data Sources
   - Test the Prometheus connection

2. Check if metrics exist:
   - Prometheus UI → Graph
   - Query: `orders_total` or `up`

3. Verify dashboard is loaded:
   - Grafana → Dashboards → Browse
   - Look for "Ticketing System - Observability Dashboard"

### Services not exposing metrics

1. Ensure services have `/metrics` endpoint
2. Check service code has Prometheus client library integrated
3. Verify annotations are correct in deployment manifests
4. See `INTEGRATION_GUIDE.md` for implementation details

## Updating Dashboards

To update the Grafana dashboard:

1. Edit `monitoring/grafana-dashboard-configmap.yaml`
2. Apply the changes:
   ```bash
   kubectl apply -f monitoring/grafana-dashboard-configmap.yaml
   ```
3. Restart Grafana to reload:
   ```bash
   kubectl rollout restart deployment/grafana -n ticketing
   ```

## Production Considerations

Before deploying to production:

1. **Change Grafana admin password**:
   - Update `monitoring/grafana-deployment.yaml` secret
   - Or change via Grafana UI after first login

2. **Enable authentication**:
   - Configure Grafana OAuth/LDAP
   - Set up Prometheus authentication

3. **Increase resource limits**:
   - Adjust CPU/memory based on metrics volume
   - Increase PVC sizes for longer retention

4. **Set up alerting**:
   - Configure Alertmanager
   - Create alert rules for critical metrics

5. **Enable TLS**:
   - Configure Ingress with TLS certificates
   - Use HTTPS for all monitoring endpoints

## Additional Resources

- [Prometheus Documentation](https://prometheus.io/docs/)
- [Grafana Documentation](https://grafana.com/docs/)
- [Integration Guide](./INTEGRATION_GUIDE.md) - How to add metrics to your services

