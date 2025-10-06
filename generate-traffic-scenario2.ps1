# Generate traffic for Scenario 2: Canary Deployment
# This script generates 200 requests to observe 90/10 traffic split

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Scenario 2: Canary Deployment (90/10)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting port-forward to Istio Ingress Gateway..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward -n istio-system svc/istio-ingressgateway 8080:80
} -Name "ingress-pf-s2" | Out-Null

Start-Sleep -Seconds 3

Write-Host "Testing gateway..." -ForegroundColor Yellow
try {
    $test = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
    Write-Host "✅ Gateway ready!" -ForegroundColor Green
}
catch {
    Write-Host "❌ Gateway not accessible!" -ForegroundColor Red
    Get-Job | Stop-Job; Get-Job | Remove-Job
    exit 1
}

Write-Host ""
Write-Host "Generating 200 requests to observe canary split..." -ForegroundColor Green
Write-Host "Expected: ~180 requests to v1 (no stars)" -ForegroundColor Gray
Write-Host "Expected: ~20 requests to v3 (red stars)" -ForegroundColor Gray
Write-Host ""

$totalRequests = 200
$count = 0
$startTime = Get-Date

try {
    1..$totalRequests | ForEach-Object {
        try {
            $response = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
            $count++

            Write-Host "." -NoNewline -ForegroundColor Green

            if ($count % 50 -eq 0) {
                $elapsed = (Get-Date) - $startTime
                $rps = [math]::Round($count / $elapsed.TotalSeconds, 2)
                $remaining = $totalRequests - $count
                Write-Host ""
                Write-Host "  [$count/$totalRequests requests, $rps req/s, $remaining remaining]" -ForegroundColor Cyan
            }

            Start-Sleep -Milliseconds 300
        }
        catch {
            Write-Host "!" -NoNewline -ForegroundColor Red
        }
    }

    Write-Host ""
    Write-Host ""
    $elapsed = (Get-Date) - $startTime
    $avgRps = [math]::Round($totalRequests / $elapsed.TotalSeconds, 2)
    Write-Host "✅ Complete!" -ForegroundColor Green
    Write-Host "  Total: $count requests" -ForegroundColor White
    Write-Host "  Time: $([math]::Round($elapsed.TotalSeconds, 1))s" -ForegroundColor White
    Write-Host "  Average: $avgRps req/s" -ForegroundColor White
}
finally {
    Write-Host ""
    Write-Host "Stopping port-forward..." -ForegroundColor Yellow
    Get-Job -Name "ingress-pf-s2" -ErrorAction SilentlyContinue | Stop-Job
    Get-Job -Name "ingress-pf-s2" -ErrorAction SilentlyContinue | Remove-Job
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Now capture screenshots in:" -ForegroundColor Yellow
Write-Host "  1. Kiali Graph (reviews v1 vs v3 traffic)" -ForegroundColor White
Write-Host "  2. Grafana Workload Dashboard (version metrics)" -ForegroundColor White
Write-Host "  3. Prometheus Query (traffic ratio)" -ForegroundColor White
Write-Host "========================================" -ForegroundColor Cyan
