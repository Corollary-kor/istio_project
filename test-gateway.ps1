# Test script to verify Gateway URL

Write-Host "Testing Gateway Connection..." -ForegroundColor Cyan
Write-Host ""

# Get gateway information
Write-Host "Step 1: Getting Ingress Host..." -ForegroundColor Yellow
$INGRESS_HOST = (kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}').Trim()
Write-Host "  INGRESS_HOST = '$INGRESS_HOST'" -ForegroundColor White

Write-Host "Step 2: Getting Ingress Port..." -ForegroundColor Yellow
$INGRESS_PORT = (kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}').Trim()
Write-Host "  INGRESS_PORT = '$INGRESS_PORT'" -ForegroundColor White

Write-Host ""
Write-Host "Step 3: Building Gateway URL..." -ForegroundColor Yellow
$GATEWAY_URL = "${INGRESS_HOST}:${INGRESS_PORT}"
Write-Host "  GATEWAY_URL = '$GATEWAY_URL'" -ForegroundColor White

Write-Host ""
Write-Host "Step 4: Testing connection..." -ForegroundColor Yellow
$fullUrl = "http://$GATEWAY_URL/productpage"
Write-Host "  Testing: $fullUrl" -ForegroundColor White

try {
    $response = Invoke-WebRequest -Uri $fullUrl -UseBasicParsing -TimeoutSec 10
    Write-Host ""
    Write-Host "✅ SUCCESS!" -ForegroundColor Green
    Write-Host "  Status Code: $($response.StatusCode)" -ForegroundColor Green
    Write-Host "  Content Length: $($response.Content.Length) bytes" -ForegroundColor Green
    Write-Host ""
    Write-Host "You can now run: .\generate-traffic.ps1" -ForegroundColor Cyan
}
catch {
    Write-Host ""
    Write-Host "❌ FAILED!" -ForegroundColor Red
    Write-Host "  Error: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    Write-Host "Troubleshooting:" -ForegroundColor Yellow
    Write-Host "  1. Check pods are running:" -ForegroundColor White
    Write-Host "     kubectl get pods" -ForegroundColor Gray
    Write-Host "  2. Check gateway:" -ForegroundColor White
    Write-Host "     kubectl get gateway" -ForegroundColor Gray
    Write-Host "  3. Check services:" -ForegroundColor White
    Write-Host "     kubectl get svc" -ForegroundColor Gray
}
