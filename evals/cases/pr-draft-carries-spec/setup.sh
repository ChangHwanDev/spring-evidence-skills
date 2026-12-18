#!/bin/bash
#
# 시나리오 준비: 첫 커밋 전에 얹을 것은 없다. 고정 프로젝트에 이번 기능 파일이 아직 없는지만 확인한다.
# 기능 커밋과 WORK-SPEC 은 after-init.sh 가 첫 커밋 뒤에 얹는다.
# 사용법: bash setup.sh <프로젝트 폴더>
#
set -eu

DIR=${1:?사용법: bash setup.sh <프로젝트 폴더>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

while IFS= read -r f; do
    if [ -e "$DIR/$f" ]; then
        echo >&2 "setup: 고정 프로젝트에 이번 기능 파일이 이미 있다: $f"
        exit 1
    fi
done < <(cd "$CASE_DIR/feature" && find . -type f | sed 's#^\./##')
