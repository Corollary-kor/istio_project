# Test direct access to productpage service

Write-Host "Testing direct access to productpage service..." -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting port-forward to productpage service..." -ForegroundColor Yellow
Start-Job -ScriptBlock {
    kubectl port-forward svc/productpage 9080:9080
} -Name "productpage-test"

Start-Sleep -Seconds 3

Write-Host "Testing http://localhost:9080/productpage ..." -ForegroundColor Yellow

try {
    $response = Invoke-WebRequest -Uri "http://localhost:9080/productpage" -UseBasicParsing -TimeoutSec 5
    Write-Host "✅ SUCCESS! Service is working." -ForegroundColor Green
    Write-Host "  Status: $($response.StatusCode)" -ForegroundColor Green
    Write-Host "  Length: $($response.Content.Length) bytes" -ForegroundColor Green
}
catch {
    Write-Host "❌ FAILED: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host ""
Write-Host "Stopping port-forward..." -ForegroundColor Yellow
Get-Job -Name "productpage-test" | Stop-Job
Get-Job -Name "productpage-test" | Remove-Job

Write-Host "Done." -ForegroundColor Green
