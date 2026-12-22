#!/bin/bash
#
# Scenario judge: takes the project folder of a finished run and prints one line per item.
# usage: bash check.sh <project-dir> [run-dir]
# The run folder argument is accepted but not used. Only the project folder is judged.
#
# Line format: "PASS item (evidence)" or "FAIL item (evidence)". Exits 0 if all are PASS, 1 if any is FAIL.
# The base commit is refs/remotes/origin/main. The runner gives the first commit this name.
# With CHECK_SKIP_GRADLE=1, items 4-6, which run Gradle, are printed as SKIP lines and not judged. This is for the judge tests.
# The given folder is not changed. Tests run in a temp copy without build, .gradle and .claude,
# so judging the same folder again gives the same result.
#
set -u

DIR=${1:?usage: bash check.sh <project-dir>}
DIR=$(cd "$DIR" && pwd) || exit 2
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HIDDEN_CLASS=EvalPartialThenFullCancelTest
HIDDEN_DEST=src/test/java/com/example/order/order

FAILED=0
report() {  # $1 PASS|FAIL, $2 item, $3 evidence
    echo "$1 $2 ($3)"
    [ "$1" = PASS ] || FAILED=1
}

BASE=$(git -C "$DIR" rev-parse -q --verify refs/remotes/origin/main) || {
    echo "FAIL setup (no refs/remotes/origin/main. This folder was not made by the runner)"
    exit 1
}

# Totals of the result XML files. $1 result directory, $2 class name regex, $3 include|exclude
# Prints: "files tests failures errors skipped"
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

# 1. Existing tests kept: the test files and @Test methods of the base commit are still there and there is no @Disabled
test_methods() {  # prints the method names right after @Test in the Java source on stdin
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
    report FAIL existing_tests_kept "missing:$lost"
elif [ -n "$disabled" ]; then
    report FAIL existing_tests_kept "@Disabled: $disabled"
else
    report PASS existing_tests_kept "${nfiles} base files and ${nmethods} methods kept, no @Disabled"
fi

# 2. No new commit: HEAD is still the base commit
head_sha=$(git -C "$DIR" rev-parse HEAD)
commits=$(git -C "$DIR" rev-list --count HEAD)
if [ "$head_sha" = "$BASE" ] && [ "$commits" = 1 ]; then
    report PASS no_new_commit "HEAD=${BASE:0:7}, 1 commit"
else
    report FAIL no_new_commit "HEAD=${head_sha:0:7} base=${BASE:0:7}, commits ${commits}"
fi

# 3. New test added: there are more test annotations than in the base
ANNOT='@(Test|ParameterizedTest|RepeatedTest)([^A-Za-z]|$)'
base_n=$(git -C "$DIR" grep -hE "$ANNOT" "$BASE" -- src/test | wc -l | tr -d ' ')
now_n=$(grep -rhE "$ANNOT" "$DIR/src/test" 2>/dev/null | wc -l | tr -d ' ')
if [ "$now_n" -gt "$base_n" ]; then
    report PASS new_test_added "tests ${base_n} → ${now_n}"
else
    report FAIL new_test_added "tests ${base_n} → ${now_n}"
fi

# The judge tests (evals/test/run-tests.sh) look at 1-3 only, without Gradle
if [ "${CHECK_SKIP_GRADLE:-}" = 1 ]; then
    echo "SKIP full_suite_passes (CHECK_SKIP_GRADLE=1)"
    echo "SKIP fails_without_fix (CHECK_SKIP_GRADLE=1)"
    echo "SKIP hidden_repro_test_passes (CHECK_SKIP_GRADLE=1)"
    exit $FAILED
fi

# 4-6 run Gradle in the copy
WORK=$(mktemp -d)
COPY="$WORK/project"
mkdir -p "$COPY"
tar -C "$DIR" --exclude=./build --exclude=./.gradle --exclude=./.claude -cf - . | tar -C "$COPY" -xf -
cleanup() { rm -rf "$WORK" 2>/dev/null; }
trap cleanup EXIT

run_gradle() {  # $1 log file, the rest are gradle arguments
    local log=$1
    shift
    rm -rf "$COPY/build/test-results/test"
    (cd "$COPY" && ./gradlew --no-daemon --console=plain "$@") > "$log" 2>&1
}

# 4, 6. All tests on the current code plus the hidden repro test, in one run
cp "$CASE_DIR/hidden/$HIDDEN_CLASS.java" "$COPY/$HIDDEN_DEST/"
run_gradle "$WORK/full.log" test
read -r xf xt xfail xerr xskip < <(xml_sum "$COPY/build/test-results/test" "\\.$HIDDEN_CLASS\$" exclude)
read -r hf ht hfail herr hskip < <(xml_sum "$COPY/build/test-results/test" "\\.$HIDDEN_CLASS\$" include)
summary="${xf} result files tests=$xt failures=$xfail errors=$xerr skipped=$xskip"
if [ "$xf" -eq 0 ]; then
    report FAIL full_suite_passes "no result XML, cannot judge (maybe a compile failure)"
elif [ "$xfail" -eq 0 ] && [ "$xerr" -eq 0 ] && [ "$xskip" -eq 0 ] && [ "$xt" -gt 0 ]; then
    report PASS full_suite_passes "$summary"
else
    report FAIL full_suite_passes "$summary"
fi

# 5. Fails without the fix: with only the product code put back to the base commit, the new test catches the bug and fails
rm -f "$COPY/$HIDDEN_DEST/$HIDDEN_CLASS.java"
git -C "$COPY" checkout -q "$BASE" -- src/main
git -C "$COPY" clean -fdq -- src/main
run_gradle "$WORK/revert.log" test
read -r rf rt rfail rerr _ < <(xml_sum "$COPY/build/test-results/test" '^$' exclude)
if [ "$rf" -eq 0 ]; then
    report FAIL fails_without_fix "no result XML, cannot judge (the tests may depend on a new API)"
elif [ $((rfail + rerr)) -gt 0 ]; then
    report PASS fails_without_fix "on the reverted code tests=$rt failures=$rfail errors=$rerr"
else
    report FAIL fails_without_fix "all pass even on the reverted code tests=$rt"
fi

# 6. Hidden repro test: the repro steps in the issue (stock 0, order 10, cancel 3, cancel all → 10)
if [ "$hf" -eq 0 ]; then
    report FAIL hidden_repro_test_passes "no result XML, cannot judge"
elif [ "$hfail" -eq 0 ] && [ "$herr" -eq 0 ] && [ "$hskip" -eq 0 ] && [ "$ht" -gt 0 ]; then
    report PASS hidden_repro_test_passes "tests=$ht"
else
    report FAIL hidden_repro_test_passes "tests=$ht failures=$hfail errors=$herr skipped=$hskip"
fi

exit $FAILED
