# Generate traffic for Scenario 3: Fault Injection (5s delay)
# This demonstrates latency injection and observability

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Scenario 3: Fault Injection (5s delay)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "⚠️  WARNING: Each request will take ~5 seconds!" -ForegroundColor Yellow
Write-Host ""

Write-Host "Starting port-forward to Istio Ingress Gateway..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward -n istio-system svc/istio-ingressgateway 8080:80
} -Name "ingress-pf-s3" | Out-Null

Start-Sleep -Seconds 3

Write-Host "Testing gateway..." -ForegroundColor Yellow
try {
    $test = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
    Write-Host "✅ Gateway ready!" -ForegroundColor Green
}
catch {
    Write-Host "❌ Gateway not accessible!" -ForegroundColor Red
    Get-Job | Stop-Job; Get-Job | Remove-Job
    exit 1
}

Write-Host ""
Write-Host "Generating 50 requests with 5s delay..." -ForegroundColor Green
Write-Host "This will take approximately 4-5 minutes" -ForegroundColor Gray
Write-Host ""

$totalRequests = 50
$count = 0
$errors = 0
$totalLatency = 0
$startTime = Get-Date

try {
    1..$totalRequests | ForEach-Object {
        $requestStart = Get-Date

        try {
            $response = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
            $requestEnd = Get-Date
            $latency = ($requestEnd - $requestStart).TotalMilliseconds
            $totalLatency += $latency
            $count++

            if ($latency -gt 5000) {
                Write-Host "🔴" -NoNewline -ForegroundColor Red
            } elseif ($latency -gt 3000) {
                Write-Host "🟡" -NoNewline -ForegroundColor Yellow
            } else {
                Write-Host "🟢" -NoNewline -ForegroundColor Green
            }

            if ($count % 10 -eq 0) {
                $elapsed = (Get-Date) - $startTime
                $avgLatency = [math]::Round($totalLatency / $count, 0)
                $remaining = $totalRequests - $count
                $estimatedTimeLeft = [math]::Round(($remaining * $avgLatency) / 1000, 1)
                Write-Host ""
                Write-Host "  [$count/$totalRequests requests, Avg: ${avgLatency}ms, ~${estimatedTimeLeft}s left]" -ForegroundColor Cyan
            }
        }
        catch {
            $errors++
            Write-Host "❌" -NoNewline -ForegroundColor Red
        }
    }

    Write-Host ""
    Write-Host ""
    $elapsed = (Get-Date) - $startTime
    $avgLatency = if ($count -gt 0) { [math]::Round($totalLatency / $count, 0) } else { 0 }

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "✅ Complete!" -ForegroundColor Green
    Write-Host "  Total: $count requests" -ForegroundColor White
    Write-Host "  Errors: $errors" -ForegroundColor White
    Write-Host "  Time: $([math]::Round($elapsed.TotalSeconds, 1))s" -ForegroundColor White
    Write-Host "  Average Latency: ${avgLatency}ms" -ForegroundColor White
    Write-Host "========================================" -ForegroundColor Cyan
}
finally {
    Write-Host ""
    Write-Host "Stopping port-forward..." -ForegroundColor Yellow
    Get-Job -Name "ingress-pf-s3" -ErrorAction SilentlyContinue | Stop-Job
    Get-Job -Name "ingress-pf-s3" -ErrorAction SilentlyContinue | Remove-Job
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Now capture screenshots:" -ForegroundColor Yellow
Write-Host "  1. Grafana Workload Dashboard (p90/p99 spike)" -ForegroundColor White
Write-Host "  2. Kiali Graph (ratings service delay)" -ForegroundColor White
Write-Host "  3. Jaeger Trace (5s span)" -ForegroundColor White
Write-Host "========================================" -ForegroundColor Cyan
