# PowerShell script to start all port-forwards for Istio observability
# Run this in a separate PowerShell window and keep it running

Write-Host "Starting port-forwards for Istio observability tools..." -ForegroundColor Cyan
Write-Host "Keep this window open!" -ForegroundColor Yellow
Write-Host ""

# Start port-forwards in background jobs
Write-Host "Starting Kiali on http://localhost:20001" -ForegroundColor Green
Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/kiali 20001:20001 } -Name "kiali-pf"

Write-Host "Starting Grafana on http://localhost:3000" -ForegroundColor Green
Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/grafana 3000:3000 } -Name "grafana-pf"

Write-Host "Starting Jaeger on http://localhost:16686" -ForegroundColor Green
Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/tracing 16686:80 } -Name "jaeger-pf"

Write-Host "Starting Prometheus on http://localhost:9090" -ForegroundColor Green
Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/prometheus 9090:9090 } -Name "prometheus-pf"

Start-Sleep -Seconds 3

Write-Host ""
Write-Host "✅ All port-forwards started!" -ForegroundColor Green
Write-Host ""
Write-Host "Access URLs:" -ForegroundColor Cyan
Write-Host "  - Kiali:      http://localhost:20001" -ForegroundColor White
Write-Host "  - Grafana:    http://localhost:3000" -ForegroundColor White
Write-Host "  - Jaeger:     http://localhost:16686" -ForegroundColor White
Write-Host "  - Prometheus: http://localhost:9090" -ForegroundColor White
Write-Host ""
Write-Host "Running jobs:" -ForegroundColor Cyan
Get-Job

Write-Host ""
Write-Host "Press Ctrl+C to stop all port-forwards" -ForegroundColor Yellow

# Keep script running
try {
    while ($true) {
        Start-Sleep -Seconds 5

        # Check if any jobs failed
        $failedJobs = Get-Job | Where-Object { $_.State -eq "Failed" }
        if ($failedJobs) {
            Write-Host "Some port-forwards failed. Restarting..." -ForegroundColor Red
            $failedJobs | Remove-Job -Force

            # Restart failed jobs
            if (-not (Get-Job -Name "kiali-pf" -ErrorAction SilentlyContinue)) {
                Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/kiali 20001:20001 } -Name "kiali-pf"
            }
            if (-not (Get-Job -Name "grafana-pf" -ErrorAction SilentlyContinue)) {
                Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/grafana 3000:3000 } -Name "grafana-pf"
            }
            if (-not (Get-Job -Name "jaeger-pf" -ErrorAction SilentlyContinue)) {
                Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/tracing 16686:80 } -Name "jaeger-pf"
            }
            if (-not (Get-Job -Name "prometheus-pf" -ErrorAction SilentlyContinue)) {
                Start-Job -ScriptBlock { kubectl port-forward -n istio-system svc/prometheus 9090:9090 } -Name "prometheus-pf"
            }
        }
    }
}
finally {
    Write-Host ""
    Write-Host "Stopping all port-forwards..." -ForegroundColor Yellow
    Get-Job | Stop-Job
    Get-Job | Remove-Job -Force
    Write-Host "All port-forwards stopped." -ForegroundColor Green
}
