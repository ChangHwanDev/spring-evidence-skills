#!/bin/bash
#
# Scenario setup: adds the issue file to the copy of the fixture project.
# usage: bash setup.sh <project-dir>
#
# The bug is already in the fixture project. OrderCancelService.cancelAll gives back the full order quantity
# without subtracting what was partially canceled. If the fixture changed and the bug is gone, this script stops.
#
set -eu

DIR=${1:?usage: bash setup.sh <project-dir>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TARGET="$DIR/src/main/java/com/example/order/order/OrderCancelService.java"

if ! grep -q 'stockRestorer.restore(order, order.getQuantity());' "$TARGET"; then
    echo >&2 "setup: the planted bug line is missing. Check the fixture project: $TARGET"
    exit 1
fi

cp "$CASE_DIR/issue.md" "$DIR/issue.md"
