# How to View Metrics in Prometheus and Grafana

## ✅ Status: Metrics Are Working!

Your services are exposing metrics and Prometheus is successfully scraping them:
- ✅ `orders_total`: 3
- ✅ `seat_reservations_failed`: 0
- ✅ `payments_failed_total`: 0

## Viewing Metrics in Prometheus

### Step 1: Access Prometheus UI

1. **Port forward Prometheus** (if not already done):
   ```powershell
   kubectl port-forward -n ticketing svc/prometheus 9090:9090
   ```

2. **Open browser**: http://localhost:9090

### Step 2: Query Metrics

In the Prometheus UI, go to the **Graph** tab and try these queries:

#### View All Three Required Metrics:
```
orders_total
seat_reservations_failed
payments_failed_total
```

#### View Total Orders:
```
sum(orders_total)
```

#### View Metrics by Service:
```
sum by (service) (orders_total)
```

#### View Rate of Orders:
```
rate(orders_total[5m])
```

### Step 3: Check Targets

1. Go to **Status → Targets**
2. You should see:
   - `order-service` - Status: **UP** ✅
   - `catalog-service` - Status: **UP** (if it has metrics) ✅

## Viewing Metrics in Grafana

### Step 1: Access Grafana UI

1. **Port forward Grafana**:
   ```powershell
   kubectl port-forward -n ticketing svc/grafana 3000:3000
   ```

2. **Open browser**: http://localhost:3000
3. **Login**: 
   - Username: `admin`
   - Password: `admin`

### Step 2: View Dashboard

1. Go to **Dashboards → Browse**
2. Find **"Ticketing System - Observability Dashboard"**
3. Click to open it

### Step 3: Verify Data

The dashboard should show:
- **Orders Total**: 3 (stat panel)
- **Seat Reservations Failed**: 0 (stat panel)
- **Payments Failed Total**: 0 (stat panel)
- **Orders Rate**: Graph showing order rate over time
- **HTTP Request Latency**: Graphs (if you have HTTP metrics)
- **Error Rate**: Graphs
- **Resource Saturation**: CPU and Memory graphs

### If Dashboard Shows "No Data"

1. **Check Prometheus Datasource**:
   - Go to **Configuration → Data Sources**
   - Click on **Prometheus**
   - Click **Test** - should show "Data source is working"
   - If not, verify URL: `http://prometheus.ticketing.svc.cluster.local:9090`

2. **Check Time Range**:
   - In the dashboard, check the time range (top right)
   - Set it to **Last 1 hour** or **Last 5 minutes**

3. **Refresh Dashboard**:
   - Click the refresh button (top right)
   - Or press `F5` to reload

4. **Check Queries**:
   - Click on a panel
   - Click **Edit**
   - Check the query - it should be: `sum(orders_total)`
   - Click **Run query** to test

## Quick Test Queries

### In Prometheus UI:

**Total Orders:**
```
sum(orders_total)
```

**Failed Operations:**
```
sum(seat_reservations_failed) + sum(payments_failed_total)
```

**Orders Over Time:**
```
sum(increase(orders_total[1m]))
```

**HTTP Request Rate:**
```
rate(http_requests_received_total[5m])
```

### In Grafana:

1. Go to **Explore** (left sidebar)
2. Select **Prometheus** datasource
3. Try these queries:
   - `sum(orders_total)`
   - `sum(seat_reservations_failed)`
   - `sum(payments_failed_total)`

## Troubleshooting

### Prometheus shows metrics but Grafana doesn't

1. **Check Grafana datasource**:
   - Configuration → Data Sources → Prometheus
   - URL should be: `http://prometheus.ticketing.svc.cluster.local:9090`
   - Test the connection

2. **Check dashboard queries**:
   - Open dashboard → Edit panel
   - Verify query matches: `sum(orders_total)`

3. **Check time range**:
   - Make sure time range includes when metrics were collected

### Metrics not showing in Prometheus

1. **Check targets**:
   - Status → Targets
   - Verify services show as **UP**

2. **Check service annotations**:
   ```bash
   kubectl get svc order-service -n ticketing -o yaml | grep prometheus
   ```

3. **Check metrics endpoint**:
   ```bash
   curl http://order.local:8080/metrics | grep orders_total
   ```

## Current Metrics Status

✅ **All metrics are working!**

- Prometheus is scraping: ✅
- Metrics are available: ✅
- All 3 required metrics exist: ✅
  - `orders_total`: 3
  - `seat_reservations_failed`: 0
  - `payments_failed_total`: 0

You should now be able to see data in both Prometheus and Grafana!

