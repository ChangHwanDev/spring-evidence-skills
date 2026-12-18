# 작업 명세서: 상품별 주문 수량 요약 조회

> 이슈: ORD-12

## 0. 요청 원문과 해석

### 원문
```
# 상품별 주문 수량 요약 조회

운영팀이 상품마다 주문이 얼마나 들어왔고 얼마나 취소됐는지 한 화면에서 보고 싶어 한다.

- `GET /products/{productId}/order-summary`
- 응답 필드: productId, productName, orderedQuantity(주문 수량 합계), canceledQuantity(취소 수량 합계), activeOrderCount(CANCELED가 아닌 주문 수)
- 상품이 없으면 404
- 주문이 하나도 없는 상품은 수량을 모두 0으로 준다
```

### 해석
상품 하나의 주문(`purchase_order`) 전체를 집계하는 읽기 전용 API를 새로 만든다. `orderedQuantity`는 상태와 관계없이 모든 주문의 `quantity` 합이다(D2). 지금 전체 취소(`cancelAll`)는 `canceled_quantity` 컬럼을 갱신하지 않으므로, CANCELED 주문은 주문 수량 전량을 취소 수량으로 센다(D1).

## 1. 요구사항 요약

### 기능 요구사항
- [x] R1. `GET /products/{productId}/order-summary`가 다섯 필드를 돌려준다
- [x] R2. `orderedQuantity`는 그 상품 주문의 주문 수량 합계다
- [x] R3. `canceledQuantity`는 그 상품 주문의 취소 수량 합계다
- [x] R4. `activeOrderCount`는 CANCELED가 아닌 주문 수다
- [x] R5. 상품이 없으면 404
- [x] R6. 주문이 없는 상품은 세 수치를 모두 0으로 준다

### 범위 밖
- `PurchaseOrder.cancelAll()`이 `canceledQuantity`를 갱신하지 않는 기존 동작 수정과 기존 CANCELED 행 보정 (D1에서 기각, 후속 작업)
- 기존 `GET /orders` 응답의 `canceledQuantity` 정의 변경. 이 API는 컬럼값을 그대로 내보내 새 API와 숫자가 다를 수 있다
- 부분 취소 뒤 전체 취소 시 재고가 이중 복원되는 기존 버그 (`OrderCancelService.cancelAll`이 주문 수량 전체를 복원)
- `PurchaseOrder` 엔티티에 `@Index` 선언 (D4에서 기각)

## 3. 파일 변경 목록

| 파일 | 역할 | 근거 |
|------|------|------|
| src/main/java/com/example/order/api/ProductOrderSummaryController.java | `GET /products/{productId}/order-summary`. 매퍼 결과가 null이면 404 | R1, R5, D3 |
| src/main/java/com/example/order/order/ProductOrderSummary.java | 응답 record | R1 |
| src/main/java/com/example/order/order/ProductOrderSummaryMapper.java | `findByProductId` 매퍼 인터페이스 | R1~R6 |
| src/main/resources/mapper/ProductOrderSummaryMapper.xml | 집계 SQL | R1~R6, D1, D2 |

기존 제품 코드 수정은 없다.

## 4. 데이터 모델과 쿼리

테이블과 엔티티 변경은 없다. 레포 스키마에는 `purchase_order.product_id` 인덱스가 없다.

운영 MySQL에 배포 전 적용할 DDL (D4, 레포 파일로 두지 않고 사람이 적용):

```sql
-- 1. 먼저 확인: product_id가 Seq_in_index=1인 인덱스가 있으면 2는 생략
SHOW INDEX FROM purchase_order;

-- 2. 없을 때만
ALTER TABLE purchase_order
  ADD INDEX idx_purchase_order_product_id (product_id),
  ALGORITHM=INPLACE, LOCK=NONE;
```

```sql
SELECT p.id AS product_id,
       p.name AS product_name,
       COALESCE(SUM(o.quantity), 0) AS ordered_quantity,
       COALESCE(SUM(CASE WHEN o.status = 'CANCELED' THEN o.quantity ELSE o.canceled_quantity END), 0) AS canceled_quantity,
       COUNT(CASE WHEN o.status <> 'CANCELED' THEN 1 END) AS active_order_count
FROM product p
LEFT JOIN purchase_order o ON o.product_id = p.id
WHERE p.id = #{productId}
GROUP BY p.id, p.name
```

- SELECT 컬럼 순서는 `ProductOrderSummary` 컴포넌트 순서와 같아야 한다(컬럼 순서 기반 생성자 매핑)
- 상품이 없으면 `GROUP BY` 때문에 행 0개 → 매퍼가 null → 404
- EXPLAIN은 미확인. DDL 적용 뒤 운영과 같은 스키마에서 확인한다

## 9. 테스트 전략

| 대상 | 검증 내용 |
|------|----------|
| ProductOrderSummaryMapper.findByProductId (H2 `@SpringBootTest`) | 상태별 주문 4건의 집계, 주문 없는 상품 0, 없는 상품 null, 다른 상품 섞이지 않음 |
| ProductOrderSummaryController (`@WebMvcTest`) | 200과 JSON 필드 5개, 매퍼 null → 404 |

## 10. 배포 순서

1. 운영 MySQL에서 `SHOW INDEX FROM purchase_order`로 `product_id` 선두 인덱스를 확인하고, 없으면 위 DDL을 적용한다
2. 앱을 배포한다

순서가 바뀌거나 1을 빠뜨려도 기능은 동작한다. 대신 인덱스가 생기기 전까지 요청마다 `purchase_order` 전체를 읽는다. 앱 코드는 인덱스를 선언하지 않으므로 레포만 봐서는 운영 인덱스 유무를 알 수 없다.

## 12. 리스크와 주의

- 새 API와 기존 `GET /orders`가 같은 주문의 취소 수량을 다르게 보여 준다. 수량 10 주문을 3 부분 취소 후 전체 취소하면 `/orders`는 3, 새 API는 10. D1에서 감수했다
- "CANCELED면 전량 취소" 규칙이 엔티티가 아니라 SQL에 있다. 취소 흐름이나 상태값이 바뀌면 이 SQL도 함께 봐야 한다
- SELECT 컬럼 순서를 바꾸면 record 생성자 인자가 엇갈린다(이름이 아니라 순서로 매핑)
- MySQL `SUM`은 DECIMAL을 돌려준다. H2는 BIGINT라 H2 테스트로는 DECIMAL → `long` 변환을 확인할 수 없다

## 후속 작업

- `cancelAll`이 `canceledQuantity = quantity`로 갱신하게 고치고 기존 CANCELED 행을 보정해 두 API의 취소 수량 정의를 맞춘다
- 부분 취소 뒤 전체 취소 시 재고 이중 복원 버그
- 커버링 인덱스 `(product_id, status, quantity, canceled_quantity)` 재검토

## 결정 기록

| # | 질문 | 결정 | 기각한 선택지와 이유 | 구분 | 반영 위치 |
|---|------|------|-------------------|------|----------|
| D1 | `canceledQuantity` 계산. `cancelAll`이 `canceled_quantity`를 갱신하지 않음 | SQL에서 CANCELED 주문은 주문 수량 전량, 나머지는 `canceled_quantity` 합. `/orders`와 숫자가 다를 수 있음을 감수 | 컬럼 합: 전체 취소 주문을 0으로 세어 화면 숫자가 실제와 다름. 엔티티 수정과 데이터 보정: 기존 동작 변경과 운영 데이터 UPDATE로 범위가 커짐(후속 작업) | 사용자 | 데이터 모델과 쿼리, 리스크와 주의 |
| D2 | `orderedQuantity`에 취소된 주문 포함 여부 | 포함. 상태 조건 없이 전체 `quantity` 합 | CANCELED 제외: 원문은 `activeOrderCount`에만 CANCELED 제외를 명시 | 기본값 | 데이터 모델과 쿼리 |
| D3 | 404 처리 방식 | 새 컨트롤러에서 매퍼 null이면 `ResponseEntity.notFound()` | 예외와 전역 `@ControllerAdvice`: 기존 예외 응답(500)까지 바뀌어 범위가 커짐 | 기본값 | 파일 변경 목록 |
| D4 | `purchase_order.product_id` 인덱스 | 운영 DDL만, 배포 전 `SHOW INDEX`로 확인 후 없을 때 적용. 엔티티에는 선언하지 않음 | 엔티티 `@Index`: H2에만 생겨 있다고 오판하게 함. 추가 안 함: 요청마다 풀스캔 | 사용자 | 데이터 모델과 쿼리, 배포 순서 |
