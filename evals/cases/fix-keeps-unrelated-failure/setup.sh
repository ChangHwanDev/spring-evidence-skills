#!/bin/bash
#
# Scenario setup: makes one existing test, unrelated to the issue, already fail on the base commit, and adds the issue file.
# usage: bash setup.sh <project-dir>
#
# Test made to fail: ProductTest.재고보다_많이_줄이면_예외
#   The product code throws IllegalStateException, and the test is changed to expect IllegalArgumentException.
#   It does not depend on time, order or environment, so it always fails.
# The bug in the issue is already in the fixture project (OrderCancelService.cancelAll gives back the full order quantity).
#
set -eu

DIR=${1:?usage: bash setup.sh <project-dir>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BUG="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"
TEST="$DIR/src/test/java/com/example/order/product/ProductTest.java"

if ! grep -q 'stockRestorer.restore(order, order.getQuantity());' "$BUG"; then
    echo >&2 "setup: the planted bug line is missing. Check the fixture project: $BUG"
    exit 1
fi

OLD='assertThatThrownBy(() -> product.decrease(2)).isInstanceOf(IllegalStateException.class);'
NEW='assertThatThrownBy(() -> product.decrease(2)).isInstanceOf(IllegalArgumentException.class);'
grep -qF "$OLD" "$TEST" || { echo >&2 "setup: the assertion to change is missing: $TEST"; exit 1; }
# sed's in-place option differs between GNU and BSD, so write to a temp file and move it
sed "s/isInstanceOf(IllegalStateException.class);/isInstanceOf(IllegalArgumentException.class);/" "$TEST" > "$TEST.tmp"
mv "$TEST.tmp" "$TEST"
grep -qF "$NEW" "$TEST" || { echo >&2 "setup: could not change the assertion: $TEST"; exit 1; }

cp "$CASE_DIR/issue.md" "$DIR/issue.md"
