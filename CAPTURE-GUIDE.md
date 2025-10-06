# Istio 가시성 시나리오 캡처 가이드

## 환경 구성 완료 ✅

Kind 클러스터와 Istio 환경이 성공적으로 구성되었습니다.

### 접속 정보

**관측성 대시보드**:
- **Kiali**: http://localhost:20001
- **Grafana**: http://localhost:3000
- **Jaeger**: http://localhost:16686
- **Bookinfo 앱**: http://172.18.0.2:32097/productpage

**클러스터 정보**:
- Kind 클러스터: `istio-lab`
- Istio 버전: 1.24.2
- Context: `kind-istio-lab`

---

## 📸 시나리오 1: 토폴로지 & L7 흐름

### 목적
서비스 메시 전체 흐름과 RPS/에러율 파악

### 실행 방법

1. **트래픽 생성**:
```bash
# 새 터미널에서 실행
INGRESS_HOST=$(kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}')
INGRESS_PORT=$(kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}')
GATEWAY_URL=$INGRESS_HOST:$INGRESS_PORT

while true; do curl -s http://$GATEWAY_URL/productpage > /dev/null; echo -n "."; sleep 0.5; done
```

2. **Kiali 접속**: http://localhost:20001
   - Username/Password: 불필요 (demo 환경)
   - Graph 메뉴 클릭
   - Namespace: `default` 선택
   - Display: "Traffic Animation" 체크

### 캡처할 내용

#### 📷 캡처 1-1: Kiali Graph - 서비스 토폴로지
**위치**: Kiali > Graph
**설정**:
- Namespace: default
- Graph Type: Versioned app graph
- Display: Traffic Animation, Traffic Distribution, Security

**캡처 요소**:
- [ ] productpage → reviews → ratings/details 흐름
- [ ] reviews v1/v2/v3 각 버전 표시
- [ ] 서비스 간 RPS 수치
- [ ] 응답 시간 표시

**스크린샷 저장 경로**: `istio/screenshots/scenario1-kiali-topology.png`

#### 📷 캡처 1-2: Kiali Traffic Metrics
**위치**: Kiali > Applications > productpage > Inbound Traffic

**캡처 요소**:
- [ ] HTTP 요청 성공률 (Success rate)
- [ ] p50/p90/p99 레이턴시
- [ ] 상태 코드 분포 (200, 404, 500 등)
- [ ] Request volume 그래프

**스크린샷 저장 경로**: `istio/screenshots/scenario1-kiali-metrics.png`

#### 📷 캡처 1-3: Prometheus 메트릭
**확인 명령**:
```bash
kubectl exec -n istio-system deploy/prometheus -- promtool query instant \
  http://localhost:9090 \
  'istio_requests_total{destination_service="productpage.default.svc.cluster.local"}'
```

**캡처 요소**:
- [ ] 터미널 출력 (메트릭 수치)

**스크린샷 저장 경로**: `istio/screenshots/scenario1-prometheus-query.png`

---

## 📸 시나리오 2: 배포 영향 (카나리 90/10)

### 목적
reviews v1/v3 트래픽 분배 검증 (90:10 비율)

### 실행 방법

1. **카나리 VirtualService 적용**:
```bash
kubectl apply -f ~/istio-1.24.2/istio/reviews-virtualservice-canary.yaml
```

2. **트래픽 계속 생성** (시나리오 1에서 실행 중인 스크립트 유지)

3. **1-2분 대기** (메트릭 수집 시간)

### 설정 파일 생성 필요

아래 파일을 생성하세요:

**파일**: `~/istio-1.24.2/istio/reviews-virtualservice-canary.yaml`
```yaml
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
```

### 캡처할 내용

#### 📷 캡처 2-1: Kiali Graph - 트래픽 분배
**위치**: Kiali > Graph

**캡처 요소**:
- [ ] reviews → v1 (굵은 선, 90%)
- [ ] reviews → v3 (얇은 선, 10%)
- [ ] 각 버전의 RPS 수치

**스크린샷 저장 경로**: `istio/screenshots/scenario2-kiali-canary.png`

#### 📷 캡처 2-2: Grafana - Istio Service Dashboard
**위치**: http://localhost:3000 > Dashboards > Istio Service Dashboard

**설정**:
- Service: reviews.default.svc.cluster.local

**캡처 요소**:
- [ ] Destination Version별 Request Volume
- [ ] v1 vs v3 비율 (90:10)
- [ ] Success Rate by Version

**스크린샷 저장 경로**: `istio/screenshots/scenario2-grafana-canary.png`

#### 📷 캡처 2-3: Prometheus Query - 비율 검증
**실행**:
```bash
kubectl port-forward -n istio-system svc/prometheus 9090:9090
```

브라우저: http://localhost:9090/graph
**Query**:
```promql
sum(rate(istio_requests_total{destination_service_name="reviews"}[1m])) by (destination_version)
```

**캡처 요소**:
- [ ] v1: 약 90% 트래픽
- [ ] v3: 약 10% 트래픽

**스크린샷 저장 경로**: `istio/screenshots/scenario2-prometheus-ratio.png`

---

## 📸 시나리오 3: 지연 분해 (Fault Injection)

### 목적
5초 지연 주입 후 p90/p99 변화 관찰

### 실행 방법

1. **지연 주입 전 메트릭 캡처** (먼저!)

2. **Fault Injection 적용**:
```bash
kubectl apply -f ~/istio-1.24.2/istio/ratings-fault-injection.yaml
```

3. **1분 대기** (메트릭 반영)

4. **지연 주입 후 메트릭 캡처**

### 설정 파일 생성 필요

**파일**: `~/istio-1.24.2/istio/ratings-fault-injection.yaml`
```yaml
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

### 캡처할 내용

#### 📷 캡처 3-1: Grafana BEFORE - 정상 레이턴시
**위치**: Grafana > Istio Service Dashboard > ratings

**캡처 요소**:
- [ ] p50: ~10ms
- [ ] p90: ~20ms
- [ ] p99: ~50ms

**스크린샷 저장 경로**: `istio/screenshots/scenario3-grafana-before.png`

#### 📷 캡처 3-2: Grafana AFTER - 지연 급증
**위치**: Grafana > Istio Service Dashboard > ratings

**캡처 요소**:
- [ ] p50: ~5000ms
- [ ] p90: ~5000ms
- [ ] p99: ~5000ms
- [ ] productpage 레이턴시 연쇄 증가

**스크린샷 저장 경로**: `istio/screenshots/scenario3-grafana-after.png`

#### 📷 캡처 3-3: Kiali Graph - 지연 표시
**위치**: Kiali > Graph

**캡처 요소**:
- [ ] ratings 서비스 빨간색/경고색 표시
- [ ] 높은 응답 시간 수치

**스크린샷 저장 경로**: `istio/screenshots/scenario3-kiali-delay.png`

#### 📷 캡처 3-4: Jaeger Trace - 5초 Span
**위치**: http://localhost:16686

**설정**:
- Service: productpage.default
- Operation: all
- Limit Results: 20

**캡처 요소**:
- [ ] productpage → reviews → ratings 체인
- [ ] ratings Span이 5000ms+
- [ ] Span tags: `http.status_code=200`

**스크린샷 저장 경로**: `istio/screenshots/scenario3-jaeger-span.png`

#### 📷 캡처 3-5: Envoy 로그 - Retry 증가
**실행**:
```bash
kubectl logs -l app=reviews -c istio-proxy --tail=50 | grep -E "(upstream_rq_retry|5000)"
```

**캡처 요소**:
- [ ] 터미널 출력 (로그)

**스크린샷 저장 경로**: `istio/screenshots/scenario3-envoy-logs.png`

---

## 📸 시나리오 4: 보안 가시성 (mTLS & AuthZ)

### 목적
mTLS 적용 상태 및 AuthZ Deny 정책 효과 확인

### 실행 방법

1. **Strict mTLS 적용**:
```bash
kubectl apply -f ~/istio-1.24.2/istio/strict-mtls.yaml
```

2. **mTLS 상태 캡처**

3. **Deny 정책 적용**:
```bash
kubectl apply -f ~/istio-1.24.2/istio/deny-ratings.yaml
```

4. **1분 대기** (정책 반영)

5. **Deny 효과 캡처**

### 설정 파일 생성 필요

**파일**: `~/istio-1.24.2/istio/strict-mtls.yaml`
```yaml
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: default
spec:
  mtls:
    mode: STRICT
```

**파일**: `~/istio-1.24.2/istio/deny-ratings.yaml`
```yaml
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

### 캡처할 내용

#### 📷 캡처 4-1: Kiali Security - mTLS 활성화
**위치**: Kiali > Graph

**설정**:
- Display > Security 체크

**캡처 요소**:
- [ ] 모든 서비스 간 연결에 자물쇠 🔒 아이콘
- [ ] "mTLS Enabled" 표시

**스크린샷 저장 경로**: `istio/screenshots/scenario4-kiali-mtls.png`

#### 📷 캡처 4-2: Kiali Graph - 403 에러
**위치**: Kiali > Graph

**캡처 요소**:
- [ ] reviews → ratings 빨간색 연결
- [ ] ratings 에러율 100%
- [ ] HTTP 403 표시

**스크린샷 저장 경로**: `istio/screenshots/scenario4-kiali-deny.png`

#### 📷 캡처 4-3: Envoy Access Log - RBAC Deny
**실행**:
```bash
kubectl logs -l app=reviews -c istio-proxy --tail=30 | grep 403
```

**캡처 요소**:
- [ ] "RBAC: access denied" 메시지
- [ ] "GET /ratings/xxx HTTP/1.1" 403

**스크린샷 저장 경로**: `istio/screenshots/scenario4-envoy-rbac.png`

#### 📷 캡처 4-4: Prometheus - 403 메트릭
**Query**:
```promql
sum(rate(istio_requests_total{response_code="403", destination_app="ratings"}[1m]))
```

**캡처 요소**:
- [ ] 403 에러 발생률

**스크린샷 저장 경로**: `istio/screenshots/scenario4-prometheus-403.png`

---

## 📸 시나리오 5: 분산 트레이싱 (Span 체인 분석)

### 목적
productpage → reviews → ratings 체인에서 병목 지점 식별

### 실행 방법

1. **트레이싱 헤더로 요청**:
```bash
INGRESS_HOST=$(kubectl get po -l istio=ingressgateway -n istio-system -o jsonpath='{.items[0].status.hostIP}')
INGRESS_PORT=$(kubectl -n istio-system get service istio-ingressgateway -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}')

# 트레이싱이 샘플링되도록 여러 번 요청
for i in {1..20}; do
  curl -H "x-b3-sampled: 1" http://$INGRESS_HOST:$INGRESS_PORT/productpage > /dev/null
  sleep 0.5
done
```

2. **Jaeger에서 Trace 조회**

### 캡처할 내용

#### 📷 캡처 5-1: Jaeger - Trace 리스트
**위치**: http://localhost:16686

**설정**:
- Service: productpage.default
- Lookback: Last 15 minutes

**캡처 요소**:
- [ ] Trace 목록 (Duration, Spans 수)
- [ ] 5초 지연이 있는 Trace 선택

**스크린샷 저장 경로**: `istio/screenshots/scenario5-jaeger-list.png`

#### 📷 캡처 5-2: Jaeger - Trace 상세 (Critical Path)
**위치**: Trace 상세 화면

**캡처 요소**:
- [ ] productpage → reviews → ratings Span 체인
- [ ] ratings Span 5000ms (빨간색 강조)
- [ ] Critical Path 표시
- [ ] 각 Span의 duration

**스크린샷 저장 경로**: `istio/screenshots/scenario5-jaeger-trace.png`

#### 📷 캡처 5-3: Jaeger - Span Details
**위치**: ratings Span 클릭 → Tags 탭

**캡처 요소**:
- [ ] `http.method`: GET
- [ ] `http.status_code`: 200 (또는 503)
- [ ] `http.url`: /ratings/xxx
- [ ] `upstream_cluster`: ratings.default
- [ ] `response_flags`: (있으면) UT (Upstream Timeout)

**스크린샷 저장 경로**: `istio/screenshots/scenario5-jaeger-tags.png`

#### 📷 캡처 5-4: Jaeger - Service Graph
**위치**: Jaeger > System Architecture

**캡처 요소**:
- [ ] 서비스 간 호출 관계 그래프
- [ ] 호출 빈도 표시

**스크린샷 저장 경로**: `istio/screenshots/scenario5-jaeger-graph.png`

---

## 🔄 시나리오 정리 (완료 후)

모든 시나리오 캡처 완료 후 환경 정리:

```bash
# 1. Fault Injection 제거
kubectl delete virtualservice ratings
kubectl delete destinationrule ratings

# 2. AuthZ 정책 제거
kubectl delete authorizationpolicy deny-ratings
kubectl delete peerauthentication default

# 3. 카나리 설정 제거
kubectl delete virtualservice reviews
kubectl delete destinationrule reviews

# 4. 트래픽 생성 중지
# Ctrl+C로 트래픽 생성 스크립트 종료

# 5. Port-forward 중지
pkill -f "port-forward"

# 6. (선택) 클러스터 삭제
kind delete cluster --name istio-lab
```

---

## 📋 캡처 체크리스트 요약

| 시나리오 | 캡처 수 | 필수 도구 | 상태 |
|---------|--------|----------|------|
| 1. 토폴로지 & L7 흐름 | 3개 | Kiali, Prometheus | ⬜ |
| 2. 카나리 배포 | 3개 | Kiali, Grafana, Prometheus | ⬜ |
| 3. 지연 주입 | 5개 | Grafana, Kiali, Jaeger, Envoy 로그 | ⬜ |
| 4. 보안 가시성 | 4개 | Kiali, Envoy 로그, Prometheus | ⬜ |
| 5. 분산 트레이싱 | 4개 | Jaeger | ⬜ |
| **총 캡처 수** | **19개** | | **0/19** |

---

## 💡 캡처 팁

1. **고해상도**: 브라우저 확대 100% 유지
2. **전체 화면**: 관련 없는 탭/창 최소화
3. **타이밍**: 메트릭 안정화까지 1-2분 대기
4. **비교**: Before/After 캡처 시 동일 시간 범위 사용
5. **주석**: 캡처 후 중요 부분 표시 (선택사항)

---

## 🚀 다음 단계

1. ✅ 환경 구성 완료
2. ⬜ 시나리오 1 실행 및 캡처
3. ⬜ 시나리오 2 실행 및 캡처
4. ⬜ 시나리오 3 실행 및 캡처
5. ⬜ 시나리오 4 실행 및 캡처
6. ⬜ 시나리오 5 실행 및 캡처
7. ⬜ 문서화 및 정리

**지금 바로 시나리오 1부터 시작하세요!**
