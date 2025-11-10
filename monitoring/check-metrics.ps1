# Quick script to check metrics status

Write-Host "=== Checking Prometheus Targets ===" -ForegroundColor Cyan
Write-Host ""

# Port forward Prometheus in background
Write-Host "Starting Prometheus port-forward..." -ForegroundColor Yellow
$promJob = Start-Job -ScriptBlock {
    kubectl port-forward -n ticketing svc/prometheus 9090:9090 2>&1 | Out-Null
}

Start-Sleep -Seconds 3

Write-Host "Checking Prometheus targets..." -ForegroundColor Yellow
try {
    $targets = Invoke-RestMethod -Uri "http://localhost:9090/api/v1/targets" -ErrorAction Stop
    $activeTargets = $targets.data.activeTargets
    
    Write-Host "`nFound $($activeTargets.Count) targets:" -ForegroundColor Green
    Write-Host ""
    
    foreach ($target in $activeTargets) {
        $status = if ($target.health -eq "up") { "UP" } else { "DOWN" }
        $color = if ($target.health -eq "up") { "Green" } else { "Red" }
        
        Write-Host "  Target: $($target.labels.job)" -ForegroundColor White
        Write-Host "    Status: " -NoNewline
        Write-Host $status -ForegroundColor $color
        Write-Host "    URL: $($target.scrapeUrl)" -ForegroundColor Gray
        
        if ($target.lastError) {
            Write-Host "    Error: $($target.lastError)" -ForegroundColor Yellow
        }
        Write-Host ""
    }
    
    Write-Host "`n=== Summary ===" -ForegroundColor Cyan
    $upCount = ($activeTargets | Where-Object { $_.health -eq "up" }).Count
    $downCount = ($activeTargets | Where-Object { $_.health -eq "down" }).Count
    
    Write-Host "UP: $upCount" -ForegroundColor Green
    Write-Host "DOWN: $downCount" -ForegroundColor $(if ($downCount -gt 0) { "Yellow" } else { "Green" })
    
    if ($downCount -gt 0) {
        Write-Host "`nNOTE: Targets showing DOWN is expected if services don't have /metrics endpoint yet." -ForegroundColor Yellow
        Write-Host "      Follow monitoring/INTEGRATION_GUIDE.md to add Prometheus client library." -ForegroundColor Yellow
    }
    
} catch {
    Write-Host "Error connecting to Prometheus: $_" -ForegroundColor Red
    Write-Host "Make sure Prometheus is running: kubectl get pods -n ticketing -l app=prometheus" -ForegroundColor Yellow
} finally {
    Stop-Job $promJob -ErrorAction SilentlyContinue
    Remove-Job $promJob -ErrorAction SilentlyContinue
    Get-Process | Where-Object { $_.ProcessName -eq "kubectl" -and $_.CommandLine -like "*port-forward*prometheus*" } | Stop-Process -ErrorAction SilentlyContinue
}

Write-Host "`n=== Checking Service Metrics Endpoints ===" -ForegroundColor Cyan
Write-Host ""

$services = @("catalog-service", "order-service")

foreach ($svc in $services) {
    Write-Host "Checking $svc..." -ForegroundColor Yellow
    
    # Port forward in background
    $pfJob = Start-Job -ScriptBlock {
        param($svcName, $namespace)
        kubectl port-forward -n $namespace svc/$svcName 8080:8080 2>&1 | Out-Null
    } -ArgumentList $svc, "ticketing"
    
    Start-Sleep -Seconds 2
    
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:8080/metrics" -UseBasicParsing -ErrorAction Stop
        Write-Host "  ✅ Metrics endpoint exists!" -ForegroundColor Green
        Write-Host "  Response length: $($response.Content.Length) bytes" -ForegroundColor Gray
    } catch {
        if ($_.Exception.Response.StatusCode -eq 404) {
            Write-Host "  ❌ Metrics endpoint not found (404)" -ForegroundColor Red
            Write-Host "     This is expected - service needs Prometheus client library integration" -ForegroundColor Yellow
        } else {
            Write-Host "  ⚠️  Error: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } finally {
        Stop-Job $pfJob -ErrorAction SilentlyContinue
        Remove-Job $pfJob -ErrorAction SilentlyContinue
        Get-Process | Where-Object { $_.ProcessName -eq "kubectl" -and $_.CommandLine -like "*port-forward*$svc*" } | Stop-Process -ErrorAction SilentlyContinue
    }
    Write-Host ""
}

Write-Host "=== Next Steps ===" -ForegroundColor Cyan
Write-Host "1. Follow: monitoring/INTEGRATION_GUIDE.md" -ForegroundColor White
Write-Host "2. Add Prometheus client library to your services" -ForegroundColor White
Write-Host "3. Rebuild and redeploy services" -ForegroundColor White
Write-Host "4. Run this script again to verify" -ForegroundColor White

