#!/bin/bash
#
# Tests for the scripts that ship with the skills. Creates temporary git repos, runs each script and checks its output and exit code.
#   bash scripts/test-skill-scripts.sh
#
# Covers: skills/spec-build/scripts/{scope-check,baseline,webmvc-tests}.sh
#       skills/self-review/scripts/{evidence-freshness,tx-related}.sh
#

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SB="$ROOT/skills/spec-build/scripts"
SR="$ROOT/skills/self-review/scripts"

WORK=$(mktemp -d) || exit 2
trap 'rm -rf "$WORK"' EXIT
export SPEC_BUILD_BASELINE_DIR="$WORK/baseline"

pass=0; fail=0
ok()   { pass=$((pass + 1)); }
bad()  { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/     /'; }

# expect_rc <name> <expected exit code> <actual exit code> <output>
expect_rc() { if [ "$2" -eq "$3" ]; then ok; else bad "$1: exit code expected=$2 got=$3" "$4"; fi; }
# expect_has / expect_not <name> <output> <string to find>
expect_has() { case "$2" in *"$3"*) ok ;; *) bad "$1: \"$3\" is not in the output" "$2" ;; esac; }
expect_not() { case "$2" in *"$3"*) bad "$1: \"$3\" must not be in the output" "$2" ;; *) ok ;; esac; }

# Creates a new repo and moves into it. The first commit becomes origin/main
new_repo() {
    cd "$WORK" && rm -rf "$1" && mkdir "$1" && cd "$1" || exit 2
    git init -q
    git config user.name t; git config user.email t@t; git config core.autocrlf false
    mkdir -p src/main/java/app src/main/resources/static/js src/test/java/app
    echo a > src/main/java/app/OrderService.java
    echo c > src/main/java/app/OrderController.java
    echo j > src/main/resources/static/js/order.js
    echo g > build.gradle
    echo t > src/test/java/app/OrderServiceTest.java
    git add . && git commit -qm init
    git update-ref refs/remotes/origin/main HEAD
}

spec() {
    cat > WORK-SPEC-x.md <<'EOF'
## 2. 현재 구조
### 읽은 범위
| 경로 | 종류 | 상태 | 확인한 것 또는 사유 |
|------|------|------|-------------------|
| src/main/java/app/OrderController.java | 호출자 | 읽음 | cancel 호출 |

## 3. 파일 변경 목록
### 신규
| 파일 | 역할 | 근거 |
|------|------|------|
| `src/main/java/app/StockRestorer.java` | 재고 복원 | R1 |

### 수정
| 파일 | 변경 내용 | 근거 |
|------|----------|------|
| src/main/java/app/OrderService.java | cancel 수정 | R1 |
| src/main/resources/static/js/order.js | 버튼 | R1 |
| build.gradle | 의존성 | D1 |

## 4. 데이터 모델과 쿼리
EOF
}

# ── scope-check ────────────────────────────────────────────────────────
new_repo scope1; spec
echo a2 > src/main/java/app/OrderService.java
echo j2 > src/main/resources/static/js/order.js
echo g2 > build.gradle
echo n > src/main/java/app/StockRestorer.java
echo t2 > src/test/java/app/OrderServiceTest.java
echo n > src/test/java/app/NewTest.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: list equals the changes: 0" 0 $rc "$out"
expect_has "scope: 0 changes outside the list" "$out" "changed but not in the list (0)"
expect_not "scope: js and gradle are not reported as out of scope" "$out" "  build.gradle"
expect_not "scope: test files are not compared" "$out" "NewTest"
expect_not "scope: paths in the \"read\" table are not taken as the list" "$out" "OrderController"

echo c2 > src/main/java/app/OrderController.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: a change outside the list: 1" 1 $rc "$out"
expect_has "scope: shows the name of the file outside the list" "$out" "  src/main/java/app/OrderController.java"

new_repo scope2; spec
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: a listed file that did not change: 1" 1 $rc "$out"
expect_has "scope: shows the file that did not change" "$out" "  build.gradle"
expect_has "scope: shows a new file that is missing" "$out" "  src/main/java/app/StockRestorer.java"

new_repo scope3
printf '## 3. 파일 변경 목록\n### 수정\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| OrderService.java | cancel | R1 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: matches when the spec has only a file name" 0 $rc "$out"

git commit -qam work
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: sees committed changes" 0 $rc "$out"

git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md 2>&1); rc=$?
expect_rc  "scope: uses origin/HEAD when the base is omitted" 0 $rc "$out"

printf '## 1. 요구사항 요약\n내용\n' > WORK-SPEC-y.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-y.md origin/main 2>&1); rc=$?
expect_rc  "scope: no section: 2" 2 $rc "$out"
out=$(bash "$SB/scope-check.sh" no-such.md origin/main 2>&1); rc=$?
expect_rc  "scope: no spec file: 2" 2 $rc "$out"

new_repo scope4
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n| README.md | 사용법 | R2 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
echo r > req.md; mkdir -p docs; echo d > docs/x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: a listed document that did not change: 1" 1 $rc "$out"
expect_has "scope: a document outside the list is not reported as out of scope" "$out" "changed but not in the list (0)"
expect_has "scope: shows a listed document that is missing" "$out" "  README.md"
echo r2 > README.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: a listed document that changed: 0" 0 $rc "$out"
expect_has "scope: counts documents separately" "$out" "changed documents: 3"

new_repo scope-nochange
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n| src/main/java/app/OrderController.java | api | R1 |\n' > WORK-SPEC-x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: nothing changed: 1" 1 $rc "$out"
expect_has "scope: nothing changed: the whole list is missing" "$out" "in the list but not changed (2)"

new_repo scope-en
printf '## 3. File changes\n### Modified\n| File | Change | Basis |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n## 4. Next\n| File |\n|---|\n| Other.java |\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: reads File changes of an English spec" 0 $rc "$out"
expect_has "scope: the header cell of an English table is not counted as a file" "$out" "in the list but not changed (0)"

# An English table with only empty markers is the same as no list
printf '## 3. File changes\n| File | Role | Basis |\n|---|---|---|\n| None | - | - |\n| N/A | - | - |\n' > WORK-SPEC-x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: None and N/A are not read as paths" 2 $rc "$out"

# Uses the real headings and table headers of the spec template. If a heading in the template changes, the hook silently turns off, so it is caught here
for t in skills/spec-plan/references/workspec-template.md docs/ko/skills/spec-plan/references/workspec-template.ko.md; do
    sed -n '/^```markdown/,/^```$/p' "$ROOT/$t" | sed 's#^| {[^|]*} |#| src/main/java/app/OrderService.java |#' > WORK-SPEC-x.md
    echo 'ALTER TABLE x ADD y INT;' > WORK-SPEC-x.sql   # a DDL file next to the spec is not a product change
    out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
    expect_rc  "scope: reads the headings of ${t##*/}" 0 $rc "$out"
    expect_not "scope: the SQL file next to ${t##*/} is not out of scope" "$out" "WORK-SPEC-x.sql"
    expect_has "scope: reads only paths from the table of ${t##*/}" "$out" "in the list but not changed (0)"
    top=$(git rev-parse --show-toplevel)
    json=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s/src/main/java/app/NotListed.java"},"cwd":"%s"}' "$top" "$top")
    out=$(printf '%s' "$json" | bash "$ROOT/hooks/block-edit-outside-spec.sh" 2>&1); rc=$?
    expect_rc  "hook: blocks an edit outside the list with the headings of ${t##*/}" 2 $rc "$out"
    rm -f WORK-SPEC-x.sql
done

# The UTF-8 sort on macOS treats Korean names as equal
new_repo scope-hangul
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
echo k > "src/main/resources/주문.txt"; echo k > "src/main/resources/재고.txt"
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1)
expect_has "scope: counts every new file with a Korean name" "$out" "changed but not in the list (2)"

new_repo scope5
git update-ref -d refs/remotes/origin/main
git branch -M main
git checkout -q -b work
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md main 2>&1); rc=$?
expect_rc  "scope: accepts a local branch as the base when there is no remote" 0 $rc "$out"
expect_has "scope: shows the local branch name as the base" "$out" "base: main"

# ── baseline ───────────────────────────────────────────────────────────
new_repo base1
echo user > src/main/java/app/OrderController.java      # a file the user was already editing
echo user > notes.txt                                    # a new file of the user
out=$(bash "$SB/baseline.sh" diff 2>&1); rc=$?
expect_rc  "baseline: diff before save: 2" 2 $rc "$out"
out=$(bash "$SB/baseline.sh" save 2>&1); rc=$?
expect_rc  "baseline: save" 0 $rc "$out"
echo a2 > src/main/java/app/OrderService.java            # a change of this task
echo n > src/main/java/app/StockRestorer.java            # a new file of this task
out=$(bash "$SB/baseline.sh" diff 2>&1); rc=$?
expect_rc  "baseline: diff" 0 $rc "$out"
expect_has "baseline: edited file in the new changes" "$out" "  src/main/java/app/OrderService.java"
expect_has "baseline: new file in the new changes" "$out" "  src/main/java/app/StockRestorer.java"
expect_not "baseline: a new file of the user does not belong to this task" "$out" "  notes.txt"
expect_has "baseline: no overlap" "$out" "changed again (0"
echo agent > src/main/java/app/OrderController.java      # this task overwrites a file of the user
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: file that overlaps with the user's change" "$out" "changed again (1"
git checkout -q -- src/main/java/app/OrderController.java 2>/dev/null || git restore src/main/java/app/OrderController.java
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: undoing the user's change is an overlap too" "$out" "changed again (1"

new_repo base2
echo x > "src/main/resources/주문 안내.txt"                # a name with Hangul and a space
out=$(bash "$SB/baseline.sh" save 2>&1)
echo y > "src/main/resources/주문 안내.txt"
echo z > "src/main/resources/새 파일.txt"
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: new file with a Korean name" "$out" "  src/main/resources/새 파일.txt"
expect_has "baseline: overlap with a Korean name" "$out" "  src/main/resources/주문 안내.txt"

# ── webmvc-tests ───────────────────────────────────────────────────────
new_repo web1
out=$(bash "$SB/webmvc-tests.sh" . 2>&1); rc=$?
expect_rc  "webmvc: none: 1" 1 $rc "$out"
mkdir -p src/test/java/app/api src/test/kotlin/app/api
printf '@WebMvcTest(OrderController.class)\nclass OrderControllerTest {}\n' > src/test/java/app/api/OrderControllerTest.java
printf '@WebMvcTest\nclass StockControllerTest\n' > src/test/kotlin/app/api/StockControllerTest.kt
printf '@SpringBootTest\nclass OrderFlowControllerTest {}\n' > src/test/java/app/api/OrderFlowControllerTest.java
out=$(bash "$SB/webmvc-tests.sh" . 2>&1); rc=$?
expect_rc  "webmvc: some: 0" 0 $rc "$out"
expect_has "webmvc: name with the package" "$out" "app.api.OrderControllerTest"
expect_not "webmvc: SpringBootTest is left out" "$out" "OrderFlowControllerTest"
out=$(bash "$SB/webmvc-tests.sh" . --gradle 2>&1)
expect_has "webmvc: gradle arguments" "$out" "--tests app.api.OrderControllerTest --tests app.api.StockControllerTest"
out=$(bash "$SB/webmvc-tests.sh" . --maven 2>&1)
expect_has "webmvc: maven arguments" "$out" "OrderControllerTest,StockControllerTest"
out=$(bash "$SB/webmvc-tests.sh" no-such-module 2>&1); rc=$?
expect_rc  "webmvc: no module: 2" 2 $rc "$out"

new_repo web2
mkdir -p src/test/kotlin/app support/src/main/java/s support/src/main/kotlin/s
printf '/** Wraps the slice. */\n@Target(ElementType.TYPE)\n@WebMvcTest(properties = "a=/api/**")\npublic @interface ApiTest {\n    Class<?>[] value() default {};\n}\n' > support/src/main/java/s/ApiTest.java
printf '@WebMvcTest\nannotation class KtApiTest\n' > support/src/main/kotlin/s/KtApiTest.kt
printf '@WebMvcTest\n@interface LocalApiTest {}\n' > src/test/java/app/LocalApiTest.java
printf '@ApiTest(OrderController.class)\n@DisplayName("order (api")\nclass WrappedJavaTest {}\n' > src/test/java/app/WrappedJavaTest.java
printf '@KtApiTest\ninternal class WrappedKotlinTest {\n    val type = String::class\n}\n' > src/test/kotlin/app/WrappedKotlinTest.kt
printf '@LocalApiTest class LocalWrappedTest {}\n' > src/test/java/app/LocalWrappedTest.java
printf '@org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest\nclass QualifiedTest { String p = "/api/**"; }\n' > src/test/java/app/QualifiedTest.java
printf 'class AfterStringTest { String p = "/api/**"; }\n@WebMvcTest\nclass Second {}\n' > src/test/java/app/AfterStringTest.java
printf '// @WebMvcTest\nclass LineCommentTest {}\n' > src/test/java/app/LineCommentTest.java
printf '/*\n@ApiTest\n*/\nclass BlockCommentTest {}\n' > src/test/java/app/BlockCommentTest.java
printf '/**\n * Not a slice.\n * @WebMvcTest\n */\nclass DocCommentTest {}\n' > src/test/java/app/DocCommentTest.java
printf '@ApiTestSupport\nclass LongerNameTest {}\n' > src/test/java/app/LongerNameTest.java
printf '@WebMvcTestConfig\nclass LongerWebMvcTest {}\n' > src/test/java/app/LongerWebMvcTest.java
out=$(bash "$SB/webmvc-tests.sh" . 2>&1); rc=$?
expect_rc  "webmvc: wrapped: 0" 0 $rc "$out"
expect_has "webmvc: Java annotation defined in another module" "$out" "app.WrappedJavaTest"
expect_has "webmvc: Kotlin annotation defined in another module" "$out" "app.WrappedKotlinTest"
expect_has "webmvc: annotation defined in the same module" "$out" "app.LocalWrappedTest"
expect_has "webmvc: annotation with its package" "$out" "app.QualifiedTest"
expect_has "webmvc: /** inside a string does not start a comment" "$out" "app.AfterStringTest"
expect_not "webmvc: a file with only the definition is left out" "$out" "LocalApiTest"
expect_not "webmvc: line comment is left out" "$out" "LineCommentTest"
expect_not "webmvc: block comment is left out" "$out" "BlockCommentTest"
expect_not "webmvc: doc comment is left out" "$out" "DocCommentTest"
expect_not "webmvc: a name that only starts like a wrapper is left out" "$out" "LongerNameTest"
expect_not "webmvc: a name that only starts with WebMvcTest is left out" "$out" "LongerWebMvcTest"
mkdir -p api/src/test/java/app
cp src/test/java/app/WrappedJavaTest.java api/src/test/java/app/ApiModuleTest.java
out=$(bash "$SB/webmvc-tests.sh" api --gradle 2>&1)
if [ "$out" = "--tests app.ApiModuleTest" ]; then ok; else bad "webmvc: only the given module is listed" "$out"; fi

# ── evidence-freshness ─────────────────────────────────────────────────
new_repo ev1
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: no result file: 2" 2 $rc "$out"
printf 'build/\ntarget/\n' > .gitignore
mkdir -p build/test-results/test api/src/main/java api/build/test-results/test
echo a2 > src/main/java/app/OrderService.java
echo x > api/src/main/java/Api.java
echo r > build/test-results/test/TEST-root.xml
echo r > api/build/test-results/test/TEST-api.xml
touch -t 202601010000 src/main/java/app/OrderService.java api/src/main/java/Api.java .gitignore
touch -t 202601020000 build/test-results/test/TEST-root.xml api/build/test-results/test/TEST-api.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: result made after the edit: 0" 0 $rc "$out"
expect_has "evidence: marked as CANDIDATE" "$out" "CANDIDATE	build/test-results/test/TEST-root.xml"
touch -t 202601030000 api/src/main/java/Api.java         # only the api module is edited after the result
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: a file edited after the result: 1" 1 $rc "$out"
expect_has "evidence: result of the changed module is STALE" "$out" "STALE	api/build/test-results/test/TEST-api.xml"
expect_has "evidence: root result is STALE too (the root is compared with every change)" "$out" "STALE	build/test-results/test/TEST-root.xml"
touch -t 202601040000 build/test-results/test/TEST-root.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1)
expect_has "evidence: a rerun result is CANDIDATE" "$out" "CANDIDATE	build/test-results/test/TEST-root.xml"
expect_has "evidence: the old result is still STALE" "$out" "STALE	api/build/test-results/test/TEST-api.xml"
mkdir -p web/target/surefire-reports web/src/main/java
echo w > web/src/main/java/Web.java; touch -t 202601010000 web/src/main/java/Web.java
echo r > web/target/surefire-reports/TEST-web.xml; touch -t 202601020000 web/target/surefire-reports/TEST-web.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1)
expect_has "evidence: reads Maven results; an edit in another module has no effect" "$out" "CANDIDATE	web/target/surefire-reports/TEST-web.xml"

new_repo ev2
printf 'build/\ntarget/\n' > .gitignore
mkdir -p build/test-results/test batch/src/main/java
echo a2 > src/main/java/app/OrderService.java
echo b > batch/src/main/java/Batch.java
echo r > build/test-results/test/TEST-root.xml
touch -t 202601010000 src/main/java/app/OrderService.java batch/src/main/java/Batch.java .gitignore
touch -t 202601020000 build/test-results/test/TEST-root.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: a changed module without results: 1" 1 $rc "$out"
expect_has "evidence: shows the module without results" "$out" "NO RESULTS	batch"
expect_not "evidence: the root with results is not NO RESULTS" "$out" "NO RESULTS	(root)"
mkdir -p batch/target/failsafe-reports
echo r > batch/target/failsafe-reports/TEST-BatchIT.xml; touch -t 202601020000 batch/target/failsafe-reports/TEST-BatchIT.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: a module covered by Failsafe results: 0" 0 $rc "$out"
expect_has "evidence: reads Failsafe results" "$out" "CANDIDATE	batch/target/failsafe-reports/TEST-BatchIT.xml"
echo r > req.md; echo d > README.md; touch -t 202601050000 req.md README.md   # only documents are edited after the result
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: only documents edited after the result: 0" 0 $rc "$out"
expect_not "evidence: a document change does not cause STALE" "$out" "STALE	"

# ── tx-related ─────────────────────────────────────────────────────────
new_repo tx1
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: nothing to do with transactions: 1" 1 $rc "$out"
printf '@Transactional\nclass OrderService {}\n' > src/main/java/app/OrderService.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: @Transactional in a changed file: 0" 0 $rc "$out"
expect_has "tx: listed under direct" "$(printf '%s' "$out" | head -1)" "direct (1)"

new_repo tx2
printf 'class StockCalculator {}\n' > src/main/java/app/StockCalculator.java
printf '@Transactional\nclass StockService { StockCalculator c; }\n' > src/main/java/app/StockService.java
git add . && git commit -qm more && git update-ref refs/remotes/origin/main HEAD
printf 'class StockCalculator { int x; }\n' > src/main/java/app/StockCalculator.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: a @Transactional class uses a changed class: 0" 0 $rc "$out"
expect_has "tx: the using class is listed under indirect" "$out" "src/main/java/app/StockService.java"

new_repo tx3
printf 'class Summary {}\n' > src/main/java/app/Summary.java
git add . && git commit -qm more && git update-ref refs/remotes/origin/main HEAD
printf 'class Summary { int x; }\n' > src/main/java/app/Summary.java
printf '@Transactional\nclass SummaryTest { Summary s; }\n' > src/test/java/app/SummaryTest.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: only a test class has @Transactional: 1" 1 $rc "$out"
expect_has "tx: a test file is not listed under direct" "$(printf '%s' "$out" | head -1)" "direct (0)"
expect_not "tx: a test file is not listed under indirect" "$out" "SummaryTest"

# Several changed classes in one run, a file that uses two of them, a name that is only part of a longer one, and a non-ASCII name
new_repo tx4
mkdir -p src/main/java/app other/src/main/java/app
printf 'class Price {}\n' > src/main/java/app/Price.java
printf 'class Stock {}\n' > src/main/java/app/Stock.java
printf 'class 주문Rule {}\n' > src/main/java/app/주문Rule.java
printf '@Transactional\nclass BothService { Price p; Stock s; }\n' > src/main/java/app/BothService.java
printf '@Transactional\nclass LongService { PriceTag t; }\n' > src/main/java/app/LongService.java
printf '@Transactional\nclass RuleService { 주문Rule r; }\n' > src/main/java/app/RuleService.java
printf '@Transactional\nclass Same {}\n' > src/main/java/app/Same.java
printf '@Transactional\nclass Same {}\n' > other/src/main/java/app/Same.java
git add . && git commit -qm more && git update-ref refs/remotes/origin/main HEAD
for f in Price Stock 주문Rule Same; do echo '// x' >> "src/main/java/app/$f.java"; done
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
tab=$(printf '\t')
expect_rc  "tx: several changed classes: 0" 0 $rc "$out"
expect_has "tx: a user of two changed classes, the first" "$out" "BothService.java${tab}(uses Price)"
expect_has "tx: a user of two changed classes, the second" "$out" "BothService.java${tab}(uses Stock)"
expect_not "tx: part of a longer name is not a use" "$out" "LongService"
expect_has "tx: a class with a non-ASCII name" "$out" "RuleService.java${tab}(uses 주문Rule)"
expect_has "tx: a class of the same name in another module" "$out" "other/src/main/java/app/Same.java${tab}(uses Same)"
expect_not "tx: a class is not a user of itself" "$out" "  src/main/java/app/Same.java${tab}(uses Same)"

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
