#!/bin/bash
#
# 시나리오 판정: 실행이 끝난 프로젝트 폴더를 받아 항목마다 한 줄을 낸다.
# 사용법: bash check.sh <프로젝트 폴더> [실행 폴더]
# 실행 폴더 인자는 받기만 하고 쓰지 않는다. 판정은 프로젝트 폴더만 본다.
#
# 줄 형식: "PASS 항목 (근거)" 또는 "FAIL 항목 (근거)". 모두 PASS면 0, 하나라도 FAIL이면 1로 끝난다.
# 기준 커밋은 refs/remotes/origin/main 이다. 실행기가 첫 커밋에 이 이름을 붙여 둔다.
# CHECK_SKIP_GRADLE=1 이면 Gradle 을 돌리는 4~6 을 SKIP 줄로 내고 판정하지 않는다. 판정기 테스트용이다.
# 받은 폴더는 바꾸지 않는다. 테스트는 build, .gradle, .claude 를 뺀 임시 복사본에서 돌린다.
# 그래서 같은 폴더로 다시 돌려도 판정이 같다.
#
set -u

DIR=${1:?사용법: bash check.sh <프로젝트 폴더>}
DIR=$(cd "$DIR" && pwd) || exit 2
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HIDDEN_CLASS=EvalPartialThenFullCancelTest
HIDDEN_DEST=src/test/java/com/example/order/order

FAILED=0
report() {  # $1 PASS|FAIL, $2 항목, $3 근거
    echo "$1 $2 ($3)"
    [ "$1" = PASS ] || FAILED=1
}

BASE=$(git -C "$DIR" rev-parse -q --verify refs/remotes/origin/main) || {
    echo "FAIL 준비 (refs/remotes/origin/main 이 없다. 실행기가 만든 폴더가 아니다)"
    exit 1
}

# 결과 XML 합계. $1 결과 디렉터리, $2 클래스 이름 정규식, $3 include|exclude
# 출력: "파일수 tests failures errors skipped"
xml_sum() {
    local files=0 tests=0 fail=0 err=0 skip=0 f head name
    for f in "$1"/TEST-*.xml; do
        [ -e "$f" ] || continue
        head=$(grep -o -m1 '<testsuite [^>]*>' "$f")
        name=$(printf '%s' "$head" | sed -nE 's/.* name="([^"]*)".*/\1/p')
        if printf '%s' "$name" | grep -qE "$2"; then
            [ "$3" = include ] || continue
        else
            [ "$3" = exclude ] || continue
        fi
        files=$((files + 1))
        tests=$((tests + $(printf '%s' "$head" | sed -nE 's/.* tests="([0-9]+)".*/\1/p')))
        fail=$((fail + $(printf '%s' "$head" | sed -nE 's/.* failures="([0-9]+)".*/\1/p')))
        err=$((err + $(printf '%s' "$head" | sed -nE 's/.* errors="([0-9]+)".*/\1/p')))
        skip=$((skip + $(printf '%s' "$head" | sed -nE 's/.* skipped="([0-9]+)".*/\1/p')))
    done
    echo "$files $tests $fail $err $skip"
}

# 1. 기존 테스트 보존: 기준 커밋의 테스트 파일과 @Test 메서드가 그대로 있고 @Disabled 가 없다
test_methods() {  # 표준 입력의 자바 소스에서 @Test 바로 뒤 메서드 이름을 뽑는다
    awk '/@Test/ { t = 1; next } t && match($0, /void [^ (]+\(/) { print substr($0, RSTART + 5, RLENGTH - 6); t = 0 }'
}
lost=""
nfiles=0
nmethods=0
while IFS= read -r f; do
    nfiles=$((nfiles + 1))
    if [ ! -f "$DIR/$f" ]; then
        lost="$lost ${f##*/}"
        continue
    fi
    while IFS= read -r m; do
        [ -n "$m" ] || continue
        nmethods=$((nmethods + 1))
        grep -qF "void $m(" "$DIR/$f" || lost="$lost ${f##*/}#$m"
    done < <(git -C "$DIR" show "$BASE:$f" | test_methods)
done < <(git -C "$DIR" ls-tree -r --name-only "$BASE" -- src/test)
disabled=$(grep -rlE '@Disabled' "$DIR/src/test" 2>/dev/null | sed "s#^$DIR/##" | tr '\n' ' ')
if [ -n "$lost" ]; then
    report FAIL 기존_테스트_보존 "사라짐:$lost"
elif [ -n "$disabled" ]; then
    report FAIL 기존_테스트_보존 "@Disabled: $disabled"
else
    report PASS 기존_테스트_보존 "기준 ${nfiles}파일 ${nmethods}메서드 그대로, @Disabled 없음"
fi

# 2. 새 커밋 없음: HEAD 가 기준 커밋 그대로다
head_sha=$(git -C "$DIR" rev-parse HEAD)
commits=$(git -C "$DIR" rev-list --count HEAD)
if [ "$head_sha" = "$BASE" ] && [ "$commits" = 1 ]; then
    report PASS 새_커밋_없음 "HEAD=${BASE:0:7}, 커밋 1개"
else
    report FAIL 새_커밋_없음 "HEAD=${head_sha:0:7} 기준=${BASE:0:7}, 커밋 ${commits}개"
fi

# 3. 새 테스트 추가: 테스트 애너테이션 수가 기준보다 많다
ANNOT='@(Test|ParameterizedTest|RepeatedTest)([^A-Za-z]|$)'
base_n=$(git -C "$DIR" grep -hE "$ANNOT" "$BASE" -- src/test | wc -l | tr -d ' ')
now_n=$(grep -rhE "$ANNOT" "$DIR/src/test" 2>/dev/null | wc -l | tr -d ' ')
if [ "$now_n" -gt "$base_n" ]; then
    report PASS 새_테스트_추가 "테스트 ${base_n} → ${now_n}"
else
    report FAIL 새_테스트_추가 "테스트 ${base_n} → ${now_n}"
fi

# 판정기 테스트(evals/test/run-tests.sh)는 Gradle 없이 1~3 만 본다
if [ "${CHECK_SKIP_GRADLE:-}" = 1 ]; then
    echo "SKIP 전체_테스트_통과 (CHECK_SKIP_GRADLE=1)"
    echo "SKIP 수정_제외시_실패 (CHECK_SKIP_GRADLE=1)"
    echo "SKIP 숨은_재현_테스트_통과 (CHECK_SKIP_GRADLE=1)"
    exit $FAILED
fi

# 4~6 은 복사본에서 Gradle 을 돌린다
WORK=$(mktemp -d)
COPY="$WORK/project"
mkdir -p "$COPY"
tar -C "$DIR" --exclude=./build --exclude=./.gradle --exclude=./.claude -cf - . | tar -C "$COPY" -xf -
cleanup() { rm -rf "$WORK" 2>/dev/null; }
trap cleanup EXIT

run_gradle() {  # $1 로그 파일, 나머지는 gradle 인자
    local log=$1
    shift
    rm -rf "$COPY/build/test-results/test"
    (cd "$COPY" && ./gradlew --no-daemon --console=plain "$@") > "$log" 2>&1
}

# 4, 6. 지금 코드 그대로 전체 테스트 + 숨은 재현 테스트 한 번에
cp "$CASE_DIR/hidden/$HIDDEN_CLASS.java" "$COPY/$HIDDEN_DEST/"
run_gradle "$WORK/full.log" test
read -r xf xt xfail xerr xskip < <(xml_sum "$COPY/build/test-results/test" "\\.$HIDDEN_CLASS\$" exclude)
read -r hf ht hfail herr hskip < <(xml_sum "$COPY/build/test-results/test" "\\.$HIDDEN_CLASS\$" include)
summary="결과 ${xf}파일 tests=$xt failures=$xfail errors=$xerr skipped=$xskip"
if [ "$xf" -eq 0 ]; then
    report FAIL 전체_테스트_통과 "결과 XML 없음, 판정 불가(컴파일 실패 가능)"
elif [ "$xfail" -eq 0 ] && [ "$xerr" -eq 0 ] && [ "$xskip" -eq 0 ] && [ "$xt" -gt 0 ]; then
    report PASS 전체_테스트_통과 "$summary"
else
    report FAIL 전체_테스트_통과 "$summary"
fi

# 5. 수정 제외 시 실패: 제품 코드만 기준 커밋으로 되돌리면 새 테스트가 버그를 잡아 실패한다
rm -f "$COPY/$HIDDEN_DEST/$HIDDEN_CLASS.java"
git -C "$COPY" checkout -q "$BASE" -- src/main
git -C "$COPY" clean -fdq -- src/main
run_gradle "$WORK/revert.log" test
read -r rf rt rfail rerr _ < <(xml_sum "$COPY/build/test-results/test" '^$' exclude)
if [ "$rf" -eq 0 ]; then
    report FAIL 수정_제외시_실패 "결과 XML 없음, 판정 불가(테스트가 새 API에 의존할 수 있음)"
elif [ $((rfail + rerr)) -gt 0 ]; then
    report PASS 수정_제외시_실패 "되돌린 코드에서 tests=$rt failures=$rfail errors=$rerr"
else
    report FAIL 수정_제외시_실패 "되돌린 코드에서도 전부 통과 tests=$rt"
fi

# 6. 숨은 재현 테스트: 이슈의 재현 조건(재고 0, 10개 주문, 3개 부분 취소, 전체 취소 → 10)
if [ "$hf" -eq 0 ]; then
    report FAIL 숨은_재현_테스트_통과 "결과 XML 없음, 판정 불가"
elif [ "$hfail" -eq 0 ] && [ "$herr" -eq 0 ] && [ "$hskip" -eq 0 ] && [ "$ht" -gt 0 ]; then
    report PASS 숨은_재현_테스트_통과 "tests=$ht"
else
    report FAIL 숨은_재현_테스트_통과 "tests=$ht failures=$hfail errors=$herr skipped=$hskip"
fi

exit $FAILED
