# Generate traffic through Istio Ingress Gateway
# This ensures Envoy proxy collects metrics

Write-Host "Traffic Generator via Istio Ingress Gateway" -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting port-forward to Istio Ingress Gateway..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward -n istio-system svc/istio-ingressgateway 8080:80
} -Name "ingress-gateway-pf" | Out-Null

Start-Sleep -Seconds 3

Write-Host "Testing gateway connection..." -ForegroundColor Yellow
try {
    $testResponse = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
    Write-Host "✅ Gateway connection successful!" -ForegroundColor Green
    Write-Host ""
}
catch {
    Write-Host "❌ Gateway connection failed!" -ForegroundColor Red
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    Get-Job | Stop-Job
    Get-Job | Remove-Job
    exit 1
}

Write-Host "Generating traffic..." -ForegroundColor Green
Write-Host "Press Ctrl+C to stop" -ForegroundColor Yellow
Write-Host ""

$count = 0
$startTime = Get-Date

try {
    while ($true) {
        try {
            $response = Invoke-WebRequest -Uri "http://localhost:8080/productpage" -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
            $count++

            Write-Host "." -NoNewline -ForegroundColor Green

            if ($count % 50 -eq 0) {
                $elapsed = (Get-Date) - $startTime
                $rps = [math]::Round($count / $elapsed.TotalSeconds, 2)
                Write-Host ""
                Write-Host "  [$count requests, $rps req/s]" -ForegroundColor Cyan
            }

            Start-Sleep -Milliseconds 500
        }
        catch {
            Write-Host "!" -NoNewline -ForegroundColor Red
            Start-Sleep -Milliseconds 1000
        }
    }
}
finally {
    Write-Host ""
    Write-Host ""
    Write-Host "Stopping port-forward..." -ForegroundColor Yellow
    Get-Job -Name "ingress-gateway-pf" | Stop-Job
    Get-Job -Name "ingress-gateway-pf" | Remove-Job
    Write-Host "Done. Total requests: $count" -ForegroundColor Green
}
