#!/bin/bash
#
# Scenario setup: nothing to add before the first commit. Only checks that the two feature changes fit the fixture project.
# after-init.sh makes the feature commits and runs the tests after the first commit.
# usage: bash setup.sh <project-dir>
#
set -eu

DIR=${1:?usage: bash setup.sh <project-dir>}

SERVICE="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"
CONTROLLER="$DIR/src/main/java/com/example/order/api/OrderController.java"
TEST="$DIR/src/test/java/com/example/order/api/OrderControllerTest.java"

grep -q 'public void cancelAll(Long orderId)' "$SERVICE" \
    || { echo >&2 "setup: OrderCancelService.cancelAll does not have the expected shape: $SERVICE"; exit 1; }
grep -q 'ResponseEntity<Void> cancelAll' "$CONTROLLER" \
    || { echo >&2 "setup: OrderController.cancelAll does not have the expected shape: $CONTROLLER"; exit 1; }
grep -q 'void 전체_취소는_204()' "$TEST" \
    || { echo >&2 "setup: no test checks the cancel-all response code: $TEST"; exit 1; }
