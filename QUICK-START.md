# Istio 가시성 실습 빠른 시작 가이드 (Windows PowerShell)

## 🚀 시작하기

### 1단계: 포트 포워딩 시작

**새 PowerShell 창 열기** (이 창은 계속 열어두세요)

```powershell
cd C:\Users\smith\VScode\ds-git\test\istio
.\start-portforward.ps1
```

또는 **수동으로 각각 실행** (권장):

**PowerShell 창 #1 - Kiali**:
```powershell
kubectl port-forward -n istio-system svc/kiali 20001:20001
```

**PowerShell 창 #2 - Grafana**:
```powershell
kubectl port-forward -n istio-system svc/grafana 3000:3000
```

**PowerShell 창 #3 - Jaeger**:
```powershell
kubectl port-forward -n istio-system svc/tracing 16686:80
```

**PowerShell 창 #4 - Prometheus**:
```powershell
kubectl port-forward -n istio-system svc/prometheus 9090:9090
```

### 2단계: 대시보드 접속 확인

브라우저에서 다음 URL 접속:
- http://localhost:20001 (Kiali)
- http://localhost:3000 (Grafana)
- http://localhost:16686 (Jaeger)
- http://localhost:9090 (Prometheus)

### 3단계: 트래픽 생성 시작

**새 PowerShell 창 열기**:

```powershell
cd C:\Users\smith\VScode\ds-git\test\istio
.\generate-traffic.ps1
```

또는 **수동으로 실행**:

```powershell
# 1. Gateway 정보 확인
$INGRESS_HOST = kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}'
$INGRESS_PORT = kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}'
$GATEWAY_URL = "${INGRESS_HOST}:${INGRESS_PORT}"

Write-Host "Gateway URL: http://$GATEWAY_URL/productpage"

# 2. 트래픽 생성 (Ctrl+C로 중지)
while ($true) {
    Invoke-WebRequest -Uri "http://$GATEWAY_URL/productpage" -UseBasicParsing | Out-Null
    Write-Host "." -NoNewline
    Start-Sleep -Milliseconds 500
}
```

---

## 📸 시나리오 1: 토폴로지 & L7 흐름

### ✅ 사전 준비
1. ✅ 포트 포워딩 실행 중
2. ✅ 트래픽 생성 실행 중 (최소 1-2분)
3. ✅ 대시보드 접속 확인

### 캡처 1-1: Kiali Graph
1. http://localhost:20001 접속
2. 좌측 메뉴 **Graph** 클릭
3. 설정:
   - Namespace: **default**
   - Graph Type: **Versioned app graph**
   - Display: **Traffic Animation**, **Traffic Distribution**, **Security** 체크
4. **스크린샷 캡처**: 서비스 간 연결과 RPS 수치 포함

### 캡처 1-2: Kiali Metrics
1. 좌측 메뉴 **Applications** 클릭
2. **productpage** 클릭
3. **Inbound Metrics** 탭 선택
4. **스크린샷 캡처**: p50/p90/p99, Success Rate, Request Volume

### 캡처 1-3: Prometheus 메트릭
```powershell
# PowerShell에서 실행
kubectl exec -n istio-system deploy/prometheus -- wget -qO- "http://localhost:9090/api/v1/query?query=istio_requests_total"
```

또는 브라우저에서:
- http://localhost:9090/graph
- Query: `istio_requests_total{destination_service="productpage.default.svc.cluster.local"}`
- **Execute** 클릭 후 스크린샷

---

## 📸 시나리오 2: 카나리 배포 (90/10)

### 설정 파일 적용

**PowerShell**:
```powershell
# 파일 생성
@"
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: reviews
spec:
  hosts:
  - reviews
  http:
  - route:
    - destination:
        host: reviews
        subset: v1
      weight: 90
    - destination:
        host: reviews
        subset: v3
      weight: 10
---
apiVersion: networking.istio.io/v1beta1
kind: DestinationRule
metadata:
  name: reviews
spec:
  host: reviews
  subsets:
  - name: v1
    labels:
      version: v1
  - name: v2
    labels:
      version: v2
  - name: v3
    labels:
      version: v3
"@ | kubectl apply -f -
```

### 1-2분 대기 후 캡처

### 캡처 2-1: Kiali Graph
- reviews v1 (굵은 선) vs v3 (얇은 선) 확인
- 각 버전의 RPS 수치

### 캡처 2-2: Grafana Dashboard
1. http://localhost:3000 접속
2. Dashboards > **Istio Service Dashboard**
3. Service: **reviews.default.svc.cluster.local**
4. **스크린샷**: Destination Version별 Request Volume

### 캡처 2-3: Prometheus Query
```
sum(rate(istio_requests_total{destination_service_name="reviews"}[1m])) by (destination_version)
```

---

## 📸 시나리오 3: 지연 주입 (5초)

### 지연 주입 전 캡처 먼저!
Grafana에서 ratings 서비스의 정상 레이턴시 캡처

### Fault Injection 적용

**PowerShell**:
```powershell
@"
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: ratings
spec:
  hosts:
  - ratings
  http:
  - fault:
      delay:
        percentage:
          value: 100
        fixedDelay: 5s
    route:
    - destination:
        host: ratings
        subset: v1
---
apiVersion: networking.istio.io/v1beta1
kind: DestinationRule
metadata:
  name: ratings
spec:
  host: ratings
  subsets:
  - name: v1
    labels:
      version: v1
"@ | kubectl apply -f -
```

### 1분 대기 후 캡처

### 캡처 3-1: Grafana BEFORE (정상)
- p50/p90/p99 정상 수치

### 캡처 3-2: Grafana AFTER (지연)
- p90/p99 5000ms+ 급증

### 캡처 3-3: Kiali Graph
- ratings 서비스 경고 표시

### 캡처 3-4: Jaeger Trace
1. http://localhost:16686
2. Service: **productpage.default**
3. Find Traces
4. 5초 이상 걸린 Trace 선택
5. ratings Span 5000ms 확인

### 캡처 3-5: Envoy 로그
```powershell
kubectl logs -l app=reviews -c istio-proxy --tail=50
```

---

## 📸 시나리오 4: 보안 가시성

### Strict mTLS 적용

**PowerShell**:
```powershell
@"
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: default
spec:
  mtls:
    mode: STRICT
"@ | kubectl apply -f -
```

### 캡처 4-1: Kiali mTLS
- Graph에서 자물쇠 아이콘 확인

### AuthZ Deny 적용

**PowerShell**:
```powershell
@"
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: deny-ratings
  namespace: default
spec:
  selector:
    matchLabels:
      app: ratings
  action: DENY
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/default/sa/bookinfo-reviews"]
"@ | kubectl apply -f -
```

### 캡처 4-2: Kiali 403 에러
- reviews → ratings 빨간색 연결

### 캡처 4-3: Envoy 로그
```powershell
kubectl logs -l app=reviews -c istio-proxy --tail=30 | Select-String "403"
```

---

## 📸 시나리오 5: 분산 트레이싱

### 트레이싱 요청 생성

**PowerShell**:
```powershell
$INGRESS_HOST = kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}'
$INGRESS_PORT = kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}'

1..20 | ForEach-Object {
    Invoke-WebRequest -Uri "http://${INGRESS_HOST}:${INGRESS_PORT}/productpage" -Headers @{"x-b3-sampled"="1"} -UseBasicParsing | Out-Null
    Start-Sleep -Milliseconds 500
}
```

### 캡처 5-1: Jaeger Trace List
- Service: productpage.default
- 5초 걸린 Trace 선택

### 캡처 5-2: Trace 상세
- productpage → reviews → ratings 체인
- ratings Span 5000ms

### 캡처 5-3: Span Tags
- http.method, http.status_code, upstream_cluster

---

## 🧹 정리

### 설정 제거
```powershell
kubectl delete virtualservice ratings
kubectl delete virtualservice reviews
kubectl delete destinationrule ratings
kubectl delete destinationrule reviews
kubectl delete authorizationpolicy deny-ratings
kubectl delete peerauthentication default
```

### 클러스터 삭제
```powershell
kind delete cluster --name istio-lab
```

---

## 💡 트러블슈팅

### 포트 포워딩이 안 됨
```powershell
# 실행 중인 port-forward 확인
Get-Job

# 모두 중지
Get-Job | Stop-Job
Get-Job | Remove-Job

# 다시 시작
kubectl port-forward -n istio-system svc/kiali 20001:20001
```

### Bookinfo 앱 접속 안 됨
```powershell
# Pod 상태 확인
kubectl get pods

# Gateway 확인
kubectl get gateway
kubectl get virtualservice
```

### 메트릭이 안 보임
```powershell
# Prometheus 타겟 확인
# http://localhost:9090/targets

# 1-2분 대기 후 다시 확인
```

---

**모든 명령어가 PowerShell에서 실행됩니다!**
