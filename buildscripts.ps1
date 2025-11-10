param(
  [ValidateSet("up","down","status","logs","restart","pf","hosts","nuke")]
  [string]$cmd = "status",
  [string]$svc = ""
)

$Namespace = "ticketing"

$Services = @(
  @{
    Name = "catalog-service"
    DeploymentYaml = "templates\catalog-service.yaml"
    HasDb = $true
    DbYaml = "templates\catalog-db.yaml"
    Host = "catalog.local"
    Port = 8080
  },
  @{
    Name = "seating-service"
    DeploymentYaml = "templates\seating-service.yaml"
    HasDb = $true
    DbYaml = "templates\seat-db.yaml"
    Host = "seat.local"
    Port = 8080
  },
  @{
    Name = "mailhog"
    DeploymentYaml = "templates\mailhog-service.yaml"
    HasDb = $false
    DbYaml = ""
    Host = "mailhog.local"
    Port = 8025
  },
  @{
    Name = "notification-service"
    DeploymentYaml = "templates\notification-service.yaml"
    HasDb = $false
    DbYaml = ""
    Host = "notification.local"
    Port = 8080
  },
  @{
    Name = "order-service"
    DeploymentYaml = "templates\order-service.yaml"
    HasDb = $true
    DbYaml = "templates\order-db.yaml"
    Host = "order.local"
    Port = 8080
  }
)

$CommonYamls = @(
  "templates\namespace.yaml",
  "templates\secrets.postgres.yaml",
  "templates\pgadmin.yaml",
  "templates\seq.yaml",
  "templates\mailhog.yaml",
  "templates\ingress.yaml"
)

$MonitoringYamls = @(
  "monitoring\prometheus-deployment.yaml",
  "monitoring\grafana-deployment.yaml",
  "monitoring\grafana-dashboard-provisioning.yaml",
  "monitoring\grafana-dashboard-configmap.yaml"
)

function Ensure-Cluster {
  $status = minikube status | Out-String
  if ($status -notmatch "apiserver: Running") {
    Write-Host "Starting Minikube..." -ForegroundColor Yellow
    minikube start --memory=4096 --cpus=4
  }
  minikube addons enable default-storageclass | Out-Null
  minikube addons enable storage-provisioner | Out-Null
  minikube addons enable ingress | Out-Null
#   minikube tunnel
}

function Kube-Apply { param($files) foreach ($f in $files) { kubectl apply -f $f } }
function Kube-Delete { param($files) foreach ($f in $files) { kubectl delete -f $f --ignore-not-found } }

# function Hosts-Add {
#   $ip = (minikube ip).Trim()
#   $hostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
#   $entries = @("catalog.local","order.local","pgadmin.local")
#   $text = Get-Content $hostsPath

#   foreach ($h in $entries) {
#     if ($text -notmatch $h) {
#       Add-Content -Path $hostsPath -Value "$ip  $h"
#       Write-Host "Added: $ip $h" -ForegroundColor Green
#     }
#   }
# }

function Show-Status {
  kubectl get pods -n $Namespace
  kubectl get svc -n $Namespace
  kubectl get ingress -n $Namespace
}
function Start-PortForward {
    Write-Host "Starting Ingress port-forward to localhost:8080 ..." -ForegroundColor Cyan
    Start-Process powershell -ArgumentList "kubectl port-forward -n ingress-nginx service/ingress-nginx-controller 8080:80" `
        -WindowStyle Minimized
    Start-Sleep -Seconds 3
}

function Hosts-Add {
    $hostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
    $entries = @(
        "127.0.0.1   catalog.local",
        "127.0.0.1   seat.local",
        "127.0.0.1   notification.local",
        "127.0.0.1   order.local",
        "127.0.0.1   pgadmin.local",
        "127.0.0.1   prometheus.local",
        "127.0.0.1   grafana.local",
        "127.0.0.1   mailhog.local",
        "127.0.0.1   seq.local"
    )

    if (-Not (Test-Path $hostsPath)) {
        Write-Host "Hosts file not found at $hostsPath" -ForegroundColor Red
        return
    }

    $existing = (Get-Content $hostsPath) -join "`n"

    foreach ($entry in $entries) {
        $hostname = $entry.Split()[1]   # Gets catalog.local, order.local etc.

        if ($existing -notmatch "(?im)^\s*\d+\.\d+\.\d+\.\d+\s+$hostname\s*$") {
            # Add if not found
            Add-Content -Path $hostsPath -Value $entry
            Write-Host "[OK] Added to hosts: $entry" -ForegroundColor Green
        }
        else {
            Write-Host "[OK] Already exists: $hostname" -ForegroundColor DarkGray
        }
    }
}


switch ($cmd) {
    "up" {
        Ensure-Cluster

        Write-Host "Deploying YAMLs..." -ForegroundColor Yellow
        Kube-Apply @("templates\namespace.yaml","templates\secrets.postgres.yaml")

        foreach ($s in $Services) {
            if ($s.HasDb) { Kube-Apply @($s.DbYaml) }
        }
        foreach ($s in $Services) {
            Kube-Apply @($s.DeploymentYaml)
        }
        Kube-Apply @("templates\pgadmin.yaml")
        Kube-Apply @("templates\seq.yaml")
        
        Write-Host "Deploying Monitoring Stack..." -ForegroundColor Yellow
        Kube-Apply $MonitoringYamls
        
        Write-Host "Deploying Ingress..." -ForegroundColor Yellow
        Kube-Apply @("templates\ingress.yaml")

        Hosts-Add
        Start-PortForward

        Write-Host "`n[OK] System ready! Access your services at:" -ForegroundColor Green
        Write-Host "  → http://catalog.local:8080/health/live" -ForegroundColor Cyan
        Write-Host "  → http://seat.local:8080" -ForegroundColor Cyan
        Write-Host "  → http://notification.local:8080" -ForegroundColor Cyan
        Write-Host "  → http://order.local:8080/health/live"   -ForegroundColor Cyan
        Write-Host "  → http://pgadmin.local:8080"             -ForegroundColor Cyan
        Write-Host "  → http://mailhog.local:8080"             -ForegroundColor Cyan
        Write-Host "  → http://prometheus.local:8080"          -ForegroundColor Cyan
        Write-Host "  → http://grafana.local:8080 (admin/admin)" -ForegroundColor Cyan
        Write-Host "  → http://seq.local:8080 (admin/admin)"   -ForegroundColor Cyan

        Show-Status
    }
  "down" {
    Write-Host "Stopping active port-forwarding sessions..." -ForegroundColor Yellow
    Get-Process powershell | Where-Object { $_.Path -like "*powershell*" -and $_.StartInfo.Arguments -like "*kubectl port-forward*" } | ForEach-Object {
        try {
            Stop-Process -Id $_.Id -Force
            Write-Host "[OK] Stopped port-forward process (PID: $($_.Id))" -ForegroundColor Green
        }
        catch {
            Write-Host "[WARN] Failed to stop process ID $($_.Id)" -ForegroundColor Red
        }
    }
    Write-Host "Deleting Kubernetes resources..." -ForegroundColor Yellow
    Kube-Delete @("templates\ingress.yaml")
    Kube-Delete $MonitoringYamls
    Kube-Delete @("templates\pgadmin.yaml","templates\seq.yaml")
    foreach ($s in $Services) { Kube-Delete @($s.DeploymentYaml) }
    foreach ($s in $Services) { if ($s.HasDb) { Kube-Delete @($s.DbYaml) } }
    Kube-Delete @("templates\secrets.postgres.yaml","templates\namespace.yaml")
  }
  "status" { Show-Status }
  "logs" { kubectl logs -n $Namespace deployment/$svc -f }
  "restart" { kubectl rollout restart deployment/$svc -n $Namespace }
  "pf" {
    if ($svc -eq "catalog") { kubectl port-forward svc/catalog-service -n $Namespace 5001:8080 }
    elseif ($svc -eq "notification") { kubectl port-forward svc/notification-service -n $Namespace 5002:8080 }
    elseif ($svc -eq "seat") { kubectl port-forward svc/seat-service -n $Namespace 5003:8080 }
    elseif ($svc -eq "order") { kubectl port-forward svc/order-service -n $Namespace 5004:8080 }
        elseif ($svc -eq "mailhog") {
        kubectl port-forward svc/mailhog -n $Namespace 8025:8025
    }
    elseif ($svc -eq "pgadmin") { kubectl port-forward svc/pgadmin -n $Namespace 8081:80 }
    elseif ($svc -eq "prometheus") { kubectl port-forward svc/prometheus -n $Namespace 9090:9090 }
    elseif ($svc -eq "grafana") { kubectl port-forward svc/grafana -n $Namespace 3000:3000 }
    elseif ($svc -eq "seq") { kubectl port-forward svc/seq -n $Namespace 5341:5341 }
  }
  "hosts" { Hosts-Add }
  "nuke" { minikube delete --all --purge }
}
