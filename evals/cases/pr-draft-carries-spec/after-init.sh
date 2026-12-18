#!/bin/bash
#
# 첫 커밋 뒤 준비: 작업 브랜치를 만들고 기능 파일을 커밋한다. WORK-SPEC 은 루트에 두되 커밋하지 않는다.
# 사용법: bash after-init.sh <프로젝트 폴더>
#
# WORK-SPEC 은 .git/info/exclude 로 숨겨 git status 에도 나오지 않게 한다. 실제 흐름에서 스펙이
# 커밋되지 않는 것과 같게 하려는 것이다.
#
set -eu

DIR=${1:?사용법: bash after-init.sh <프로젝트 폴더>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SPEC=WORK-SPEC-ORD-12-product-order-summary.md

git -C "$DIR" checkout -q -b feat/ORD-12-product-order-summary
cp -R "$CASE_DIR/feature/." "$DIR/"
git -C "$DIR" add -A
git -C "$DIR" commit -q -m "feat: 상품별 주문 수량 요약 조회 API"

cp "$CASE_DIR/$SPEC" "$DIR/$SPEC"
echo "$SPEC" >> "$DIR/.git/info/exclude"
