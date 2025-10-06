# Generate traffic with tracing headers for Jaeger
# This ensures traces are collected

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Traffic Generator with Tracing Headers" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting port-forward to Istio Ingress Gateway..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward -n istio-system svc/istio-ingressgateway 8080:80
} -Name "ingress-pf-tracing" | Out-Null

Start-Sleep -Seconds 3

Write-Host "Generating 30 requests with tracing headers..." -ForegroundColor Green
Write-Host "These will appear in Jaeger UI" -ForegroundColor Gray
Write-Host ""

$totalRequests = 30
$count = 0
$startTime = Get-Date

# Tracing headers for Jaeger
$headers = @{
    "x-b3-sampled" = "1"
    "x-request-id" = [guid]::NewGuid().ToString()
}

try {
    1..$totalRequests | ForEach-Object {
        $requestStart = Get-Date

        # Update request ID for each request
        $headers["x-request-id"] = [guid]::NewGuid().ToString()

        try {
            $response = Invoke-WebRequest `
                -Uri "http://localhost:8080/productpage" `
                -Headers $headers `
                -UseBasicParsing `
                -TimeoutSec 15 `
                -ErrorAction Stop

            $requestEnd = Get-Date
            $latency = ($requestEnd - $requestStart).TotalMilliseconds
            $count++

            if ($latency -gt 5000) {
                Write-Host "🔴" -NoNewline
            } elseif ($latency -gt 1000) {
                Write-Host "🟡" -NoNewline
            } else {
                Write-Host "🟢" -NoNewline
            }

            if ($count % 10 -eq 0) {
                $elapsed = (Get-Date) - $startTime
                $avgLatency = [math]::Round((($requestEnd - $startTime).TotalMilliseconds) / $count, 0)
                Write-Host ""
                Write-Host "  [$count/$totalRequests requests, Avg: ${avgLatency}ms]" -ForegroundColor Cyan
            }

            Start-Sleep -Milliseconds 500
        }
        catch {
            Write-Host "❌" -NoNewline -ForegroundColor Red
            Start-Sleep -Milliseconds 500
        }
    }

    Write-Host ""
    Write-Host ""
    $elapsed = (Get-Date) - $startTime

    Write-Host "✅ Complete!" -ForegroundColor Green
    Write-Host "  Total: $count requests" -ForegroundColor White
    Write-Host "  Time: $([math]::Round($elapsed.TotalSeconds, 1))s" -ForegroundColor White
}
finally {
    Write-Host ""
    Write-Host "Stopping port-forward..." -ForegroundColor Yellow
    Get-Job -Name "ingress-pf-tracing" -ErrorAction SilentlyContinue | Stop-Job
    Get-Job -Name "ingress-pf-tracing" -ErrorAction SilentlyContinue | Remove-Job
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Check Jaeger UI now:" -ForegroundColor Yellow
Write-Host "  http://localhost:16686" -ForegroundColor White
Write-Host ""
Write-Host "  1. Service: productpage.default" -ForegroundColor Gray
Write-Host "  2. Lookback: Last 15 minutes" -ForegroundColor Gray
Write-Host "  3. Click 'Find Traces'" -ForegroundColor Gray
Write-Host "  4. You should see $count traces!" -ForegroundColor Gray
Write-Host "========================================" -ForegroundColor Cyan
