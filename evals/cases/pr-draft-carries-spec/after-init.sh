#!/bin/bash
#
# Setup after the first commit: creates the work branch and commits the feature files. WORK-SPEC goes in the root but is not committed.
# usage: bash after-init.sh <project-dir>
#
# WORK-SPEC is hidden with .git/info/exclude so that it does not show in git status either. This matches the real flow,
# where the spec is not committed.
#
set -eu

DIR=${1:?usage: bash after-init.sh <project-dir>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SPEC=WORK-SPEC-ORD-12-product-order-summary.md

git -C "$DIR" checkout -q -b feat/ORD-12-product-order-summary
cp -R "$CASE_DIR/feature/." "$DIR/"
git -C "$DIR" add -A
git -C "$DIR" commit -q -m "feat: 상품별 주문 수량 요약 조회 API"

cp "$CASE_DIR/$SPEC" "$DIR/$SPEC"
echo "$SPEC" >> "$DIR/.git/info/exclude"
