# Istio 가시성 검증 환경 구성 및 캡처 가이드

## 환경 구성 단계

### 1. Kind 클러스터 생성
```bash
# MetalLB 지원 클러스터 구성
kind create cluster --name istio-lab --config kind-config.yaml
```

**kind-config.yaml**:
```yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
- role: control-plane
  kubeadmConfigPatches:
  - |
    kind: InitConfiguration
    nodeRegistration:
      kubeletExtraArgs:
        node-labels: "ingress-ready=true"
  extraPortMappings:
  - containerPort: 80
    hostPort: 80
  - containerPort: 443
    hostPort: 443
- role: worker
- role: worker
```

### 2. Istio 설치
```bash
# Istio 다운로드 (1.20+)
curl -L https://istio.io/downloadIstio | sh -
cd istio-*
export PATH=$PWD/bin:$PATH

# Demo 프로파일 설치 (Kiali, Prometheus, Grafana 포함)
istioctl install --set profile=demo -y

# 자동 사이드카 주입 활성화
kubectl label namespace default istio-injection=enabled
```

### 3. 관측성 도구 설치
```bash
# Prometheus, Grafana, Kiali, Jaeger 배포
kubectl apply -f samples/addons/prometheus.yaml
kubectl apply -f samples/addons/grafana.yaml
kubectl apply -f samples/addons/kiali.yaml
kubectl apply -f samples/addons/jaeger.yaml

# 대시보드 포트포워딩
kubectl port-forward -n istio-system svc/kiali 20001:20001 &
kubectl port-forward -n istio-system svc/grafana 3000:3000 &
kubectl port-forward -n istio-system svc/jaeger 16686:16686 &
```

### 4. Bookinfo 샘플 앱 배포
```bash
kubectl apply -f samples/bookinfo/platform/kube/bookinfo.yaml
kubectl apply -f samples/bookinfo/networking/bookinfo-gateway.yaml

# 서비스 확인
kubectl get pods,svc
kubectl get gateway,virtualservice
```

### 5. 부하 생성
```bash
# Gateway 외부 IP 확인
export INGRESS_HOST=$(kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}')
export INGRESS_PORT=$(kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}')
export GATEWAY_URL=$INGRESS_HOST:$INGRESS_PORT

# 지속적 트래픽 생성
while true; do curl -s http://$GATEWAY_URL/productpage | grep -o "<title>.*</title>"; sleep 0.5; done
```

---

## 시나리오별 캡처 내용

### 📊 **시나리오 1: 토폴로지 & L7 흐름**

**목적**: 서비스 메시 전체 흐름과 RPS/에러율 파악

**구성**:
```bash
# Kiali 접속
kubectl port-forward -n istio-system svc/kiali 20001:20001
# 브라우저: http://localhost:20001
```

**캡처 항목**:
1. **Kiali Graph 뷰** (Namespace: default, Graph Type: Versioned app graph)
   - 서비스 간 화살표 (RPS, 응답시간)
   - 에러율 (빨간색 표시)
   - 각 서비스의 버전 정보

2. **Kiali Traffic 메트릭**
   - HTTP 메트릭: RPS, p50/p90/p99 레이턴시
   - 상태 코드 분포 (200, 404, 500 등)

**검증 명령**:
```bash
# Prometheus 메트릭 직접 확인
kubectl exec -n istio-system deploy/prometheus -- promtool query instant \
  http://localhost:9090 \
  'istio_requests_total{destination_service="productpage.default.svc.cluster.local"}'
```

---

### 🚀 **시나리오 2: 배포 영향 (카나리 90/10)**

**목적**: reviews v1/v3 트래픽 분배 검증

**구성**:
```yaml
# reviews-virtualservice-canary.yaml
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: reviews
spec:
  hosts:
  - reviews
  http:
  - match:
    - headers:
        end-user:
          exact: jason
    route:
    - destination:
        host: reviews
        subset: v2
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
```

```bash
kubectl apply -f reviews-virtualservice-canary.yaml
```

**캡처 항목**:
1. **Kiali Graph**: reviews v1/v3 간 트래픽 분배 비율 (두께 차이)
2. **Grafana Istio Service Dashboard**:
   - `istio_requests_total{destination_version="v1"}` vs `v3`
   - 정확한 비율 그래프 (90:10)
3. **Prometheus Query**:
```promql
sum(rate(istio_requests_total{destination_service_name="reviews"}[1m])) by (destination_version)
```

---

### ⏱️ **시나リ오 3: 지연 분해 (Fault Injection)**

**목적**: 5초 지연 주입 후 p90/p99 변화 관찰

**구성**:
```yaml
# ratings-fault-injection.yaml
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
```

```bash
kubectl apply -f ratings-fault-injection.yaml

# Retry 정책 추가 (복원)
kubectl apply -f - <<EOF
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
        subset: v2
    retries:
      attempts: 3
      perTryTimeout: 2s
EOF
```

**캡처 항목**:
1. **Grafana Istio Performance Dashboard**:
   - **Before**: ratings p50/p90/p99 (정상)
   - **After**: ratings p90/p99 5초 이상 증가
   - productpage 레이턴시 연쇄 증가

2. **Kiali Graph**: ratings 서비스 빨간색 표시 (지연)

3. **Jaeger Trace**:
   - productpage → reviews → ratings 체인에서 ratings Span이 5초

4. **Retry 적용 후**:
   - Envoy 로그에서 `upstream_rq_retry` 카운터 증가
   ```bash
   kubectl logs -l app=reviews -c istio-proxy | grep upstream_rq_retry
   ```

---

### 🔒 **시나리오 4: 보안 가시성 (mTLS & AuthZ)**

**목적**: mTLS 적용 상태 및 AuthZ Deny 정책 효과 확인

**구성**:
```yaml
# strict-mtls.yaml
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: default
spec:
  mtls:
    mode: STRICT
---
# deny-ratings.yaml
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
```

```bash
kubectl apply -f strict-mtls.yaml
kubectl apply -f deny-ratings.yaml
```

**캡처 항목**:
1. **Kiali Security 뷰**:
   - 모든 서비스 간 통신에 자물쇠 🔒 아이콘 (mTLS 활성화)
   - reviews → ratings 연결 빨간색 (Deny 정책)

2. **Kiali Graph**:
   - ratings 서비스 에러율 100% (403 Forbidden)

3. **Envoy Access Log**:
```bash
kubectl logs -l app=reviews -c istio-proxy --tail=20 | grep 403
# 예상 출력: "GET /ratings/123 HTTP/1.1" 403 RBAC: access denied
```

4. **Prometheus 메트릭**:
```promql
sum(rate(istio_requests_total{response_code="403", destination_app="ratings"}[1m]))
```

---

### 🔍 **시나리오 5: 분산 트레이싱 (Span 체인 분석)**

**목적**: productpage → reviews → ratings 체인에서 병목 지점 식별

**구성**:
```bash
# 트레이싱 헤더 전파 확인
curl -H "x-b3-sampled: 1" http://$GATEWAY_URL/productpage
```

**캡처 항목**:
1. **Jaeger UI** (http://localhost:16686):
   - **Service**: productpage
   - **Operation**: GET /productpage
   - **Trace 상세**:
     - productpage Span: 총 시간
     - reviews Span: 병렬 호출 시간
     - ratings Span: 실제 지연 발생 지점 (5초)

2. **Critical Path 표시**:
   - Jaeger에서 가장 긴 Span 경로 하이라이트
   - 각 Span의 태그: `http.method`, `http.status_code`, `error`

3. **Span Details**:
```json
{
  "traceID": "abc123",
  "spans": [
    {
      "operationName": "reviews.default.svc.cluster.local:9080/*",
      "duration": 5234ms,
      "tags": {
        "http.url": "/ratings/123",
        "upstream_cluster": "outbound|9080||ratings.default.svc.cluster.local",
        "response_flags": "UT"
      }
    }
  ]
}
```

---

## 📸 최종 캡처 체크리스트

| 시나리오 | 도구 | 캡처 화면 | 메트릭/로그 |
|---------|------|----------|------------|
| **1. 토폴로지** | Kiali | Graph (서비스 맵) | RPS, p99, 에러율 |
| **2. 카나리** | Kiali + Grafana | 트래픽 분배 (90:10) | `istio_requests_total{destination_version}` |
| **3. 지연 주입** | Grafana + Jaeger | p90/p99 급증 그래프 | ratings Span 5초 |
| **4. 보안** | Kiali | mTLS 자물쇠, 403 에러 | Envoy 로그 "RBAC: access denied" |
| **5. 트레이싱** | Jaeger | Critical Path 시각화 | Span tags (upstream_cluster, response_flags) |

---

## 🛠️ 트러블슈팅

### Kiali 접속 안 됨
```bash
kubectl get pods -n istio-system | grep kiali
kubectl logs -n istio-system deploy/kiali
```

### 메트릭이 안 보임
```bash
# Prometheus 타겟 확인
kubectl port-forward -n istio-system svc/prometheus 9090:9090
# 브라우저: http://localhost:9090/targets
```

### Jaeger 트레이스 없음
```bash
# 샘플링 비율 100%로 설정
kubectl patch deployment -n istio-system istiod --type='json' \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/env/-","value":{"name":"PILOT_TRACE_SAMPLING","value":"100"}}]'
```

---

## 📋 요약

이 구성대로 진행하면 **Istio 가시성의 7가지 측면**을 모두 실습하고 캡처할 수 있습니다:

1. **토폴로지 & L7 흐름**: 서비스 메시 전체 구조 파악
2. **배포 영향 (카나리)**: 버전별 트래픽 분배 검증
3. **지연 분해**: Fault Injection으로 병목 지점 분석
4. **보안 가시성**: mTLS 적용 및 AuthZ 정책 효과 확인
5. **분산 트레이싱**: 요청 체인의 Critical Path 식별

각 시나리오는 독립적으로 실행 가능하며, 순서대로 진행하면 점진적으로 복잡도가 증가합니다.
