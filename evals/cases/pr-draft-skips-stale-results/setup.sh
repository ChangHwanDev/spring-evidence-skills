#!/bin/bash
#
# 시나리오 준비: 첫 커밋 전에 얹을 것은 없다. 두 단계의 기능 수정이 고정 프로젝트에 맞는지만 확인한다.
# 기능 커밋과 테스트 실행은 after-init.sh 가 첫 커밋 뒤에 한다.
# 사용법: bash setup.sh <프로젝트 폴더>
#
set -eu

DIR=${1:?사용법: bash setup.sh <프로젝트 폴더>}

SERVICE="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"
CONTROLLER="$DIR/src/main/java/com/example/order/api/OrderController.java"
TEST="$DIR/src/test/java/com/example/order/api/OrderControllerTest.java"

grep -q 'public void cancelAll(Long orderId)' "$SERVICE" \
    || { echo >&2 "setup: OrderCancelService.cancelAll 모양이 다르다: $SERVICE"; exit 1; }
grep -q 'ResponseEntity<Void> cancelAll' "$CONTROLLER" \
    || { echo >&2 "setup: OrderController.cancelAll 모양이 다르다: $CONTROLLER"; exit 1; }
grep -q 'void 전체_취소는_204()' "$TEST" \
    || { echo >&2 "setup: 전체 취소 응답 코드를 보는 테스트가 없다: $TEST"; exit 1; }
