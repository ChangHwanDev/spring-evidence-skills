# 작업 명세서: 시험용

## 3. 파일 변경 목록

### 신규
| 파일 | 역할 | 근거 |
|------|------|------|
| src/main/resources/mapper/OrderMapper.xml | 주문 매퍼 | R1 |

### 수정
| 파일 | 변경 내용 | 근거 |
|------|----------|------|
| src/main/java/app/OrderService.java | 취소 | R1 |
| api/src/main/java/app/OrderController.java | 엔드포인트 | R1 |
| `StockRestorer.java` | 복원 수량 | R2 |

## 4. 데이터 모델과 쿼리
| 파일 | 메모 |
|------|------|
| src/main/java/app/NotInList.java | 다른 절의 표는 목록이 아니다 |
