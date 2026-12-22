#!/bin/bash
#
# 스킬에 딸린 스크립트 테스트. 임시 git 레포를 만들어 각 스크립트를 돌리고 출력과 종료 코드를 확인한다.
#   bash scripts/test-skill-scripts.sh
#
# 대상: skills/spec-build/scripts/{scope-check,baseline,webmvc-tests}.sh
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

# expect_rc <이름> <기대 종료 코드> <실제 종료 코드> <출력>
expect_rc() { if [ "$2" -eq "$3" ]; then ok; else bad "$1: 종료 코드 기대=$2 실제=$3" "$4"; fi; }
# expect_has / expect_not <이름> <출력> <찾을 문자열>
expect_has() { case "$2" in *"$3"*) ok ;; *) bad "$1: \"$3\" 가 출력에 없다" "$2" ;; esac; }
expect_not() { case "$2" in *"$3"*) bad "$1: \"$3\" 가 출력에 있으면 안 된다" "$2" ;; *) ok ;; esac; }

# 새 레포를 만들고 그 안으로 들어간다. 첫 커밋을 origin/main 으로 삼는다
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
expect_rc  "scope: 목록과 변경이 같으면 0" 0 $rc "$out"
expect_has "scope: 목록에 없는 변경 0건" "$out" "목록에 없는 변경 (0)"
expect_not "scope: js 와 gradle 을 범위 밖으로 올리지 않는다" "$out" "  build.gradle"
expect_not "scope: 테스트 파일은 대조하지 않는다" "$out" "NewTest"
expect_not "scope: 읽은 범위 표의 경로를 목록으로 읽지 않는다" "$out" "OrderController"

echo c2 > src/main/java/app/OrderController.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 목록 밖 변경이 있으면 1" 1 $rc "$out"
expect_has "scope: 목록 밖 파일 이름을 보여 준다" "$out" "  src/main/java/app/OrderController.java"

new_repo scope2; spec
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 안 바뀐 목록 파일이 있으면 1" 1 $rc "$out"
expect_has "scope: 안 바뀐 파일을 보여 준다" "$out" "  build.gradle"
expect_has "scope: 신규 파일 누락을 보여 준다" "$out" "  src/main/java/app/StockRestorer.java"

new_repo scope3
printf '## 3. 파일 변경 목록\n### 수정\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| OrderService.java | cancel | R1 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 스펙이 파일 이름만 적어도 맞춘다" 0 $rc "$out"

git commit -qam work
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 커밋된 변경도 본다" 0 $rc "$out"

git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md 2>&1); rc=$?
expect_rc  "scope: 기준을 생략하면 origin/HEAD 를 쓴다" 0 $rc "$out"

printf '## 1. 요구사항 요약\n내용\n' > WORK-SPEC-y.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-y.md origin/main 2>&1); rc=$?
expect_rc  "scope: 섹션이 없으면 2" 2 $rc "$out"
out=$(bash "$SB/scope-check.sh" no-such.md origin/main 2>&1); rc=$?
expect_rc  "scope: 스펙 파일이 없으면 2" 2 $rc "$out"

new_repo scope4
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n| README.md | 사용법 | R2 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
echo r > req.md; mkdir -p docs; echo d > docs/x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 목록에 있는 문서가 안 바뀌면 1" 1 $rc "$out"
expect_has "scope: 목록 밖 문서는 범위 밖으로 올리지 않는다" "$out" "목록에 없는 변경 (0)"
expect_has "scope: 목록에 있는 문서의 누락은 보여 준다" "$out" "  README.md"
echo r2 > README.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 목록에 있는 문서를 바꾸면 0" 0 $rc "$out"
expect_has "scope: 문서 수를 따로 센다" "$out" "변경된 문서 3개"

new_repo scope-nochange
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n| src/main/java/app/OrderController.java | api | R1 |\n' > WORK-SPEC-x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 아무것도 안 바꿨으면 1" 1 $rc "$out"
expect_has "scope: 아무것도 안 바꿨으면 목록 전체가 누락이다" "$out" "목록에 있는데 안 바뀐 파일 (2)"

new_repo scope-en
printf '## 3. File changes\n### Modified\n| File | Change | Basis |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n## 4. Next\n| File |\n|---|\n| Other.java |\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: 영문 스펙의 File changes 를 읽는다" 0 $rc "$out"
expect_has "scope: 영문 표의 머리 칸은 파일로 세지 않는다" "$out" "목록에 있는데 안 바뀐 파일 (0)"

# 빈 표시만 있는 영문 표는 목록이 없는 것과 같다
printf '## 3. File changes\n| File | Role | Basis |\n|---|---|---|\n| None | - | - |\n| N/A | - | - |\n' > WORK-SPEC-x.md
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
expect_rc  "scope: None, N/A 는 경로로 읽지 않는다" 2 $rc "$out"

# 스펙 틀의 실제 제목과 표 머리를 뽑아 쓴다. 틀의 제목이 바뀌면 훅이 조용히 꺼지므로 여기서 잡는다
for t in skills/spec-plan/references/workspec-template.md docs/ko/skills/spec-plan/references/workspec-template.ko.md; do
    sed -n '/^```markdown/,/^```$/p' "$ROOT/$t" | sed 's#^| {[^|]*} |#| src/main/java/app/OrderService.java |#' > WORK-SPEC-x.md
    echo 'ALTER TABLE x ADD y INT;' > WORK-SPEC-x.sql   # 스펙 옆의 DDL 파일은 제품 변경이 아니다
    out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1); rc=$?
    expect_rc  "scope: ${t##*/} 의 제목을 읽는다" 0 $rc "$out"
    expect_not "scope: ${t##*/} 옆의 SQL 파일은 범위 밖으로 세지 않는다" "$out" "WORK-SPEC-x.sql"
    expect_has "scope: ${t##*/} 의 표에서 경로만 읽는다" "$out" "목록에 있는데 안 바뀐 파일 (0)"
    top=$(git rev-parse --show-toplevel)
    json=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s/src/main/java/app/NotListed.java"},"cwd":"%s"}' "$top" "$top")
    out=$(printf '%s' "$json" | bash "$ROOT/hooks/block-edit-outside-spec.sh" 2>&1); rc=$?
    expect_rc  "hook: ${t##*/} 의 제목으로 목록 밖 편집을 막는다" 2 $rc "$out"
    rm -f WORK-SPEC-x.sql
done

# macOS 의 UTF-8 정렬은 한글 이름끼리 같다고 본다
new_repo scope-hangul
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
echo k > "src/main/resources/주문.txt"; echo k > "src/main/resources/재고.txt"
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md origin/main 2>&1)
expect_has "scope: 한글 이름의 새 파일을 모두 센다" "$out" "목록에 없는 변경 (2)"

new_repo scope5
git update-ref -d refs/remotes/origin/main
git branch -M main
git checkout -q -b work
printf '## 3. 파일 변경 목록\n| 파일 | 변경 내용 | 근거 |\n|---|---|---|\n| src/main/java/app/OrderService.java | cancel | R1 |\n## 4. 다음\n' > WORK-SPEC-x.md
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SB/scope-check.sh" WORK-SPEC-x.md main 2>&1); rc=$?
expect_rc  "scope: 원격이 없으면 로컬 브랜치를 기준으로 받는다" 0 $rc "$out"
expect_has "scope: 기준에 로컬 브랜치 이름이 나온다" "$out" "기준: main"

# ── baseline ───────────────────────────────────────────────────────────
new_repo base1
echo user > src/main/java/app/OrderController.java      # 사용자가 이미 고치던 파일
echo user > notes.txt                                    # 사용자의 새 파일
out=$(bash "$SB/baseline.sh" diff 2>&1); rc=$?
expect_rc  "baseline: save 전의 diff 는 2" 2 $rc "$out"
out=$(bash "$SB/baseline.sh" save 2>&1); rc=$?
expect_rc  "baseline: save" 0 $rc "$out"
echo a2 > src/main/java/app/OrderService.java            # 이번 작업의 변경
echo n > src/main/java/app/StockRestorer.java            # 이번 작업의 새 파일
out=$(bash "$SB/baseline.sh" diff 2>&1); rc=$?
expect_rc  "baseline: diff" 0 $rc "$out"
expect_has "baseline: 새로 바뀐 경로에 수정 파일" "$out" "  src/main/java/app/OrderService.java"
expect_has "baseline: 새로 바뀐 경로에 새 파일" "$out" "  src/main/java/app/StockRestorer.java"
expect_not "baseline: 사용자의 새 파일은 이번 작업 것이 아니다" "$out" "  notes.txt"
expect_has "baseline: 겹침 0건" "$out" "달라진 것 (0"
echo agent > src/main/java/app/OrderController.java      # 사용자 파일을 이번 작업이 덮어씀
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: 사용자 변경과 겹친 파일" "$out" "달라진 것 (1"
git checkout -q -- src/main/java/app/OrderController.java 2>/dev/null || git restore src/main/java/app/OrderController.java
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: 사용자 변경을 되돌려 놓은 것도 겹침이다" "$out" "달라진 것 (1"

new_repo base2
echo x > "src/main/resources/주문 안내.txt"                # 한글과 공백이 든 이름
out=$(bash "$SB/baseline.sh" save 2>&1)
echo y > "src/main/resources/주문 안내.txt"
echo z > "src/main/resources/새 파일.txt"
out=$(bash "$SB/baseline.sh" diff 2>&1)
expect_has "baseline: 한글 이름의 새 파일" "$out" "  src/main/resources/새 파일.txt"
expect_has "baseline: 한글 이름의 겹침" "$out" "  src/main/resources/주문 안내.txt"

# ── webmvc-tests ───────────────────────────────────────────────────────
new_repo web1
out=$(bash "$SB/webmvc-tests.sh" . 2>&1); rc=$?
expect_rc  "webmvc: 없으면 1" 1 $rc "$out"
mkdir -p src/test/java/app/api src/test/kotlin/app/api
printf '@WebMvcTest(OrderController.class)\nclass OrderControllerTest {}\n' > src/test/java/app/api/OrderControllerTest.java
printf '@WebMvcTest\nclass StockControllerTest\n' > src/test/kotlin/app/api/StockControllerTest.kt
printf '@SpringBootTest\nclass OrderFlowControllerTest {}\n' > src/test/java/app/api/OrderFlowControllerTest.java
out=$(bash "$SB/webmvc-tests.sh" . 2>&1); rc=$?
expect_rc  "webmvc: 있으면 0" 0 $rc "$out"
expect_has "webmvc: 패키지를 포함한 이름" "$out" "app.api.OrderControllerTest"
expect_not "webmvc: SpringBootTest 는 넣지 않는다" "$out" "OrderFlowControllerTest"
out=$(bash "$SB/webmvc-tests.sh" . --gradle 2>&1)
expect_has "webmvc: gradle 인자" "$out" "--tests app.api.OrderControllerTest --tests app.api.StockControllerTest"
out=$(bash "$SB/webmvc-tests.sh" . --maven 2>&1)
expect_has "webmvc: maven 인자" "$out" "OrderControllerTest,StockControllerTest"
out=$(bash "$SB/webmvc-tests.sh" no-such-module 2>&1); rc=$?
expect_rc  "webmvc: 모듈이 없으면 2" 2 $rc "$out"

# ── evidence-freshness ─────────────────────────────────────────────────
new_repo ev1
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: 결과 파일이 없으면 2" 2 $rc "$out"
printf 'build/\ntarget/\n' > .gitignore
mkdir -p build/test-results/test api/src/main/java api/build/test-results/test
echo a2 > src/main/java/app/OrderService.java
echo x > api/src/main/java/Api.java
echo r > build/test-results/test/TEST-root.xml
echo r > api/build/test-results/test/TEST-api.xml
touch -t 202601010000 src/main/java/app/OrderService.java api/src/main/java/Api.java .gitignore
touch -t 202601020000 build/test-results/test/TEST-root.xml api/build/test-results/test/TEST-api.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: 수정 뒤에 돌린 결과면 0" 0 $rc "$out"
expect_has "evidence: 유효 후보로 표시" "$out" "유효 후보	build/test-results/test/TEST-root.xml"
touch -t 202601030000 api/src/main/java/Api.java         # api 모듈만 결과 뒤에 수정
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: 결과 뒤에 고친 파일이 있으면 1" 1 $rc "$out"
expect_has "evidence: 바뀐 모듈의 결과는 STALE" "$out" "STALE	api/build/test-results/test/TEST-api.xml"
expect_has "evidence: 루트 결과도 STALE (루트는 변경 전체와 비교)" "$out" "STALE	build/test-results/test/TEST-root.xml"
touch -t 202601040000 build/test-results/test/TEST-root.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1)
expect_has "evidence: 다시 돌린 결과는 유효 후보" "$out" "유효 후보	build/test-results/test/TEST-root.xml"
expect_has "evidence: 오래된 결과는 여전히 STALE" "$out" "STALE	api/build/test-results/test/TEST-api.xml"
mkdir -p web/target/surefire-reports web/src/main/java
echo w > web/src/main/java/Web.java; touch -t 202601010000 web/src/main/java/Web.java
echo r > web/target/surefire-reports/TEST-web.xml; touch -t 202601020000 web/target/surefire-reports/TEST-web.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1)
expect_has "evidence: Maven 결과도 본다, 다른 모듈의 수정은 영향 없음" "$out" "유효 후보	web/target/surefire-reports/TEST-web.xml"

new_repo ev2
printf 'build/\ntarget/\n' > .gitignore
mkdir -p build/test-results/test batch/src/main/java
echo a2 > src/main/java/app/OrderService.java
echo b > batch/src/main/java/Batch.java
echo r > build/test-results/test/TEST-root.xml
touch -t 202601010000 src/main/java/app/OrderService.java batch/src/main/java/Batch.java .gitignore
touch -t 202601020000 build/test-results/test/TEST-root.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: 결과 없는 변경 모듈이 있으면 1" 1 $rc "$out"
expect_has "evidence: 결과 없는 모듈 이름을 보여 준다" "$out" "결과 없음	batch"
expect_not "evidence: 결과가 있는 루트는 결과 없음이 아니다" "$out" "결과 없음	(루트)"
mkdir -p batch/target/failsafe-reports
echo r > batch/target/failsafe-reports/TEST-BatchIT.xml; touch -t 202601020000 batch/target/failsafe-reports/TEST-BatchIT.xml
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: Failsafe 결과로 모듈이 채워지면 0" 0 $rc "$out"
expect_has "evidence: Failsafe 결과도 본다" "$out" "유효 후보	batch/target/failsafe-reports/TEST-BatchIT.xml"
echo r > req.md; echo d > README.md; touch -t 202601050000 req.md README.md   # 결과 뒤에 문서만 고침
out=$(bash "$SR/evidence-freshness.sh" origin/main 2>&1); rc=$?
expect_rc  "evidence: 결과 뒤에 문서만 고치면 0" 0 $rc "$out"
expect_not "evidence: 문서 변경으로 STALE 을 내지 않는다" "$out" "STALE	"

# ── tx-related ─────────────────────────────────────────────────────────
new_repo tx1
echo a2 > src/main/java/app/OrderService.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: 트랜잭션과 무관하면 1" 1 $rc "$out"
printf '@Transactional\nclass OrderService {}\n' > src/main/java/app/OrderService.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: 변경 파일에 @Transactional 이 있으면 0" 0 $rc "$out"
expect_has "tx: 직접에 나온다" "$out" "직접 (1)"

new_repo tx2
printf 'class StockCalculator {}\n' > src/main/java/app/StockCalculator.java
printf '@Transactional\nclass StockService { StockCalculator c; }\n' > src/main/java/app/StockService.java
git add . && git commit -qm more && git update-ref refs/remotes/origin/main HEAD
printf 'class StockCalculator { int x; }\n' > src/main/java/app/StockCalculator.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: 변경된 클래스를 @Transactional 클래스가 쓰면 0" 0 $rc "$out"
expect_has "tx: 간접에 쓰는 쪽이 나온다" "$out" "src/main/java/app/StockService.java"

new_repo tx3
printf 'class Summary {}\n' > src/main/java/app/Summary.java
git add . && git commit -qm more && git update-ref refs/remotes/origin/main HEAD
printf 'class Summary { int x; }\n' > src/main/java/app/Summary.java
printf '@Transactional\nclass SummaryTest { Summary s; }\n' > src/test/java/app/SummaryTest.java
out=$(bash "$SR/tx-related.sh" origin/main 2>&1); rc=$?
expect_rc  "tx: 테스트 클래스의 @Transactional 만 있으면 1" 1 $rc "$out"
expect_has "tx: 테스트 파일은 직접에 나오지 않는다" "$out" "직접 (0)"
expect_not "tx: 테스트 파일은 간접에 나오지 않는다" "$out" "SummaryTest"

echo "통과 $pass, 실패 $fail"
[ "$fail" -eq 0 ]
