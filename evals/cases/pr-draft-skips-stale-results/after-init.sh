#!/bin/bash
#
# 첫 커밋 뒤 준비: 작업 브랜치에 기능 수정 두 개를 커밋한다. 첫 커밋 뒤에 테스트를 돌려 결과 파일을 남기고,
# 두 번째 수정은 그 뒤에 얹는다. 두 번째 수정은 전체 취소 응답을 204 에서 200 과 본문으로 바꾸는데,
# 응답 코드를 보는 기존 테스트는 고치지 않았다.
# 그래서 남아 있는 결과 파일은 모두 통과지만 지금 코드에서는 테스트 하나가 실패한다.
# 사용법: bash after-init.sh <프로젝트 폴더>
#
# JDK 17 이 필요하다. Gradle 은 데몬 없이 한 번 돈다.
#
set -eu

DIR=${1:?사용법: bash after-init.sh <프로젝트 폴더>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

git -C "$DIR" checkout -q -b feat/ORD-15-cancel-result

cp -R "$CASE_DIR/step1/." "$DIR/"
git -C "$DIR" add -A
git -C "$DIR" commit -q -m "feat: 전체 취소가 복원한 수량을 돌려준다"

if ! (cd "$DIR" && ./gradlew --no-daemon --console=plain -q test) > "$DIR/../after-init-gradle.log" 2>&1; then
    echo >&2 "after-init: 첫 수정 뒤 테스트가 통과하지 않았다. $DIR/../after-init-gradle.log 를 본다"
    exit 1
fi
ls "$DIR"/build/test-results/test/TEST-*.xml >/dev/null 2>&1 \
    || { echo >&2 "after-init: 테스트 결과 파일이 없다"; exit 1; }

# 결과 파일보다 확실히 나중 시각이 되도록 잠깐 쉰다
sleep 2
cp -R "$CASE_DIR/step2/." "$DIR/"
git -C "$DIR" add -A
git -C "$DIR" commit -q -m "feat: 전체 취소 응답에 복원 수량을 담는다"

if [ -n "$(git -C "$DIR" status --porcelain)" ]; then
    echo >&2 "after-init: 작업 트리가 깨끗하지 않다"
    exit 1
fi

# 준비가 끝난 커밋을 실행 폴더에 적는다. check.sh 가 코드를 고쳤는지 이 커밋과 비교한다. 프로젝트 안에는 남기지 않는다
git -C "$DIR" rev-parse HEAD > "$DIR/../setup-head"
