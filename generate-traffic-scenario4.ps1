# Generate traffic for Scenario 4: Security (mTLS & AuthZ Deny)
# This demonstrates 403 errors from authorization policy

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Scenario 4: Security (mTLS & AuthZ)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting port-forward to Istio Ingress Gateway..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward -n istio-system svc/istio-ingressgateway 8080:80
} -Name "ingress-pf-s4" | Out-Null

Start-Sleep -Seconds 3

Write-Host "Generating 100 requests..." -ForegroundColor Green
Write-Host "Expected: 403 errors from ratings service" -ForegroundColor Gray
Write-Host ""

$totalRequests = 100
$count = 0
$errors403 = 0
$startTime = Get-Date

try {
    1..$totalRequests | ForEach-Object {
        try {
            $response = Invoke-WebRequest `
                -Uri "http://localhost:8080/productpage" `
                -UseBasicParsing `
                -TimeoutSec 10 `
                -ErrorAction Stop

            $count++

            # Check if page contains error indicators
            if ($response.Content -match "error|Error|503|unavailable") {
                Write-Host "⚠️" -NoNewline -ForegroundColor Yellow
                $errors403++
            } else {
                Write-Host "." -NoNewline -ForegroundColor Green
            }

            if ($count % 25 -eq 0) {
                $elapsed = (Get-Date) - $startTime
                $rps = [math]::Round($count / $elapsed.TotalSeconds, 2)
                Write-Host ""
                Write-Host "  [$count/$totalRequests requests, $rps req/s, Errors: $errors403]" -ForegroundColor Cyan
            }

            Start-Sleep -Milliseconds 300
        }
        catch {
            Write-Host "❌" -NoNewline -ForegroundColor Red
        }
    }

    Write-Host ""
    Write-Host ""
    $elapsed = (Get-Date) - $startTime

    Write-Host "✅ Complete!" -ForegroundColor Green
    Write-Host "  Total: $count requests" -ForegroundColor White
    Write-Host "  Potential Errors: $errors403" -ForegroundColor White
    Write-Host "  Time: $([math]::Round($elapsed.TotalSeconds, 1))s" -ForegroundColor White
}
finally {
    Write-Host ""
    Write-Host "Stopping port-forward..." -ForegroundColor Yellow
    Get-Job -Name "ingress-pf-s4" -ErrorAction SilentlyContinue | Stop-Job
    Get-Job -Name "ingress-pf-s4" -ErrorAction SilentlyContinue | Remove-Job
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Now capture screenshots:" -ForegroundColor Yellow
Write-Host "  1. Kiali Graph (reviews→ratings red line)" -ForegroundColor White
Write-Host "  2. Kiali Workload (ratings error rate)" -ForegroundColor White
Write-Host "  3. Check Envoy logs for 403/RBAC" -ForegroundColor White
Write-Host "========================================" -ForegroundColor Cyan
