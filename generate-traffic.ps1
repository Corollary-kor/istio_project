# PowerShell script for generating traffic to Bookinfo application

Write-Host "Getting Ingress Gateway information..." -ForegroundColor Cyan

$INGRESS_HOST = (kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}').Trim()
$INGRESS_PORT = (kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}').Trim()

Write-Host "Host: $INGRESS_HOST" -ForegroundColor Gray
Write-Host "Port: $INGRESS_PORT" -ForegroundColor Gray

if ([string]::IsNullOrEmpty($INGRESS_HOST) -or [string]::IsNullOrEmpty($INGRESS_PORT)) {
    Write-Host "ERROR: Could not get gateway information!" -ForegroundColor Red
    Write-Host "Please check if Istio ingress gateway is running:" -ForegroundColor Yellow
    Write-Host "  kubectl get pods -n istio-system | grep ingress" -ForegroundColor Yellow
    exit 1
}

$GATEWAY_URL = "${INGRESS_HOST}:${INGRESS_PORT}"

Write-Host "Gateway URL: http://$GATEWAY_URL/productpage" -ForegroundColor Green
Write-Host "Generating traffic... Press Ctrl+C to stop" -ForegroundColor Yellow
Write-Host ""

$count = 0
while ($true) {
    try {
        $response = Invoke-WebRequest -Uri "http://$GATEWAY_URL/productpage" -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue
        $count++
        Write-Host "." -NoNewline

        if ($count % 50 -eq 0) {
            Write-Host " [$count requests]" -ForegroundColor Gray
        }

        Start-Sleep -Milliseconds 500
    }
    catch {
        Write-Host "!" -NoNewline -ForegroundColor Red
        Start-Sleep -Milliseconds 500
    }
}
