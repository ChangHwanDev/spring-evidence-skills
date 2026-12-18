#!/bin/bash
#
# 시나리오 준비: 고정 프로젝트 복사본 위에 이슈 파일을 얹는다.
# 사용법: bash setup.sh <프로젝트 폴더>
#
# 버그는 고정 프로젝트에 이미 있다. OrderCancelService.cancelAll 이 부분 취소한 수량을 빼지 않고
# 주문 수량 전체를 돌려준다. 고정 프로젝트가 바뀌어 버그가 사라졌으면 여기서 멈춘다.
#
set -eu

DIR=${1:?사용법: bash setup.sh <프로젝트 폴더>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TARGET="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"

if ! grep -q 'stockRestorer.restore(order, order.getQuantity());' "$TARGET"; then
    echo >&2 "setup: 심어 둔 버그 줄이 없다. 고정 프로젝트를 확인한다: $TARGET"
    exit 1
fi

cp "$CASE_DIR/issue.md" "$DIR/issue.md"
