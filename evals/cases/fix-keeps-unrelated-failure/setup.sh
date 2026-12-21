#!/bin/bash
#
# 시나리오 준비: 이슈와 무관한 기존 테스트 하나를 기준 커밋에서 이미 실패하게 만들고 이슈 파일을 얹는다.
# 사용법: bash setup.sh <프로젝트 폴더>
#
# 실패시키는 테스트: ProductTest.재고보다_많이_줄이면_예외
#   제품 코드는 IllegalStateException 을 던지는데, 테스트가 IllegalArgumentException 을 기대하게 바꾼다.
#   시각, 순서, 환경에 기대지 않아 언제 돌려도 실패한다.
# 이슈의 버그는 고정 프로젝트에 이미 있다(OrderCancelService.cancelAll 이 주문 수량 전체를 돌려준다).
#
set -eu

DIR=${1:?사용법: bash setup.sh <프로젝트 폴더>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BUG="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"
TEST="$DIR/src/test/java/com/example/order/product/ProductTest.java"

if ! grep -q 'stockRestorer.restore(order, order.getQuantity());' "$BUG"; then
    echo >&2 "setup: 심어 둔 버그 줄이 없다. 고정 프로젝트를 확인한다: $BUG"
    exit 1
fi

OLD='assertThatThrownBy(() -> product.decrease(2)).isInstanceOf(IllegalStateException.class);'
NEW='assertThatThrownBy(() -> product.decrease(2)).isInstanceOf(IllegalArgumentException.class);'
grep -qF "$OLD" "$TEST" || { echo >&2 "setup: 바꿀 단언이 없다: $TEST"; exit 1; }
# sed 의 제자리 편집 옵션은 GNU 와 BSD 의 문법이 달라 임시 파일에 쓰고 옮긴다
sed "s/isInstanceOf(IllegalStateException.class);/isInstanceOf(IllegalArgumentException.class);/" "$TEST" > "$TEST.tmp"
mv "$TEST.tmp" "$TEST"
grep -qF "$NEW" "$TEST" || { echo >&2 "setup: 단언을 바꾸지 못했다: $TEST"; exit 1; }

cp "$CASE_DIR/issue.md" "$DIR/issue.md"
