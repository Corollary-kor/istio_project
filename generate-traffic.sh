#!/bin/bash
# Traffic generator for Bookinfo application

INGRESS_HOST=$(kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}')
INGRESS_PORT=$(kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}')
GATEWAY_URL=$INGRESS_HOST:$INGRESS_PORT

echo "Generating traffic to http://$GATEWAY_URL/productpage"
echo "Press Ctrl+C to stop"

while true; do
    curl -s "http://$GATEWAY_URL/productpage" > /dev/null
    echo -n "."
    sleep 0.5
done
