# spring-evidence-skills

[![CI](https://github.com/ChangHwanDev/spring-evidence-skills/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ChangHwanDev/spring-evidence-skills/actions/workflows/ci.yml)

[English](README.md)

Spring 백엔드 작업을 Claude Code에 맡길 때 쓰는 스킬, 에이전트, 훅입니다. **요구사항을 받아 QA에 넘기기까지** AI에게 무엇을 맡기고 무엇을 사람이 확인할지를 절차로 정리했습니다.

설치되는 스킬과 에이전트는 영문이고, 답은 사용자가 쓰는 언어로 합니다. 읽기용 한국어판은 [`docs/ko/`](docs/ko/)에 있습니다.

> **상태: 초안.** 라이선스와 플러그인 설치 방식은 아직 정하지 않았습니다. 훅과 스킬에 딸린 스크립트는 자동 테스트가 있고, main에 push할 때마다 CI가 Linux, macOS(bash 3.2), Windows(Git Bash)에서 돌립니다. 다른 브랜치에서는 Linux에서만 돌립니다. CI는 모델을 부르지 않습니다. 스킬 절차는 행동 평가 시나리오 3개로 재고, 결과는 [`evals/RESULTS.md`](evals/RESULTS.md)에 있습니다.

## 왜 만들었나

AI에게 일을 맡기면 시키지 않은 일까지 합니다. 고치라는 파일 옆의 파일을 같이 고치고, 확인하려고 운영 DB에 쿼리를 날리고, 끝났다며 직접 커밋합니다. 돌리지 않은 테스트나 수정 전에 돌린 테스트를 "통과했습니다"라고 보고하는 것도 같은 종류입니다. 하나하나는 도우려는 행동이지만 사람이 정한 범위를 넘습니다.

이 레포는 그 넘는 자리를 막습니다. 범위는 스펙으로 정합니다. 목록 밖 제품 파일은 편집하는 순간 훅이 막고, 끝난 뒤 스크립트로 한 번 더 대조합니다. 완료 보고는 테스트 결과 파일로 다시 확인합니다. 되돌리기 어려운 명령은 문서로 부탁하지 않고 훅으로 막습니다.

원칙은 네 가지입니다.

- **시키지 않은 변경은 들어오지 않는다.** 바꿀 파일마다 요청의 근거가 있고, 목록 밖 변경은 기계로 걸러 사람에게 묻는다
- **근거 없는 완료는 없다.** 체크 하나, 통과 하나마다 무엇으로 확인했는지가 따라온다
- **되돌리기 어려운 일은 사람이 한다.** 커밋, 상태 전환, 외부 댓글, 운영 DB, 캐시와 큐 비우기는 승인이나 훅으로 막는다
- **에이전트는 데이터 값을 보지 않는다.** DB는 접속할 수 있을 때만 스키마와 실행 계획을 보고, 데이터 값은 개인정보가 섞일 수 있어 사람에게 요청한다

대상은 MyBatis와 JPA를 함께 쓰는 MySQL 기반 Spring 서비스입니다. 범위를 일부러 좁혔습니다.

## 흐름

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/flow-ko-dark.png">
  <img src="docs/flow-ko-light.png" alt="스킬 흐름: 요구사항, /spec-plan, /spec-build, /self-review, 커밋, /pr-draft, /qa-evidence">
</picture>

파란 상자는 사람이 부르는 스킬, 보라 타원은 스킬이 부르는 에이전트, 노란 상자는 사람이 하는 일입니다. 점선 화살표는 스킬이 부르는 쪽이고, 점선 상자는 아무 단계에서나 쓰는 보조 스킬입니다. 커밋은 사람이 하고, `/pr-draft`는 커밋된 변경으로 본문을 만듭니다. 훅을 등록하면 모든 단계에서 커밋, 운영 DB, 파괴 명령을 막습니다.

스킬 원문을 한 화면에서 보려면 [`docs/index.html`](docs/index.html)을 내려받아 브라우저로 여세요. GitHub에서는 HTML 소스로만 보입니다.

## 언제 쓰나

| 겪는 문제 | 쓰는 것 |
|---|---|
| 구현 전에 범위와 결정을 못 박고 싶다 | [`/spec-plan`](docs/ko/skills/spec-plan/SKILL.ko.md) → [`/spec-build`](docs/ko/skills/spec-build/SKILL.ko.md) |
| QA 버그를 고쳤다는데, 그 테스트가 정말 버그를 잡는지 모르겠다 | [`/fix-from-repro`](docs/ko/skills/fix-from-repro/SKILL.ko.md) |
| 트랜잭션 경계가 맞는지 매번 같은 질문을 다시 떠올린다 (자기 호출, 트랜잭션 안의 SQS, 락과 커밋 순서) | [`/tx-boundary-audit`](docs/ko/skills/tx-boundary-audit/SKILL.ko.md) |
| 어떻게 고쳤든 PR 전에 한 번 리뷰를 받고 싶다 | [`/self-review`](docs/ko/skills/self-review/SKILL.ko.md) |
| 리뷰어가 코드를 읽기 전에 무엇을 어떻게 확인했는지 알아야 한다 | [`/pr-draft`](docs/ko/skills/pr-draft/SKILL.ko.md) |
| AI가 "확인했습니다"라고 하는데 실제로 확인했는지 모르겠다 | [`/qa-evidence`](docs/ko/skills/qa-evidence/SKILL.ko.md) |
| 스펙이나 변경 내용이 길어 한눈에 안 읽힌다 | [`/explain-html`](docs/ko/skills/explain-html/SKILL.ko.md) (보조) |
| 설계 리뷰가 칭찬과 일반론으로 끝난다 | [`design-critic`](docs/ko/agents/design-critic.ko.md) 에이전트 |
| 구현이 스펙에 없는 변경까지 끌고 들어온다 | 편집 순간에는 [`hooks/block-edit-outside-spec.sh`](hooks/block-edit-outside-spec.sh), 끝난 뒤에는 [`spec-reviewer`](docs/ko/agents/spec-reviewer.ko.md) 에이전트 |
| AI가 운영 DB에 쿼리를 날리거나, 캐시와 큐를 비우거나, 직접 커밋한다 | [`hooks/`](hooks/) (최선 노력 방어, 아래 한계 참고) |

## 무엇을 맡기고 무엇을 직접 확인하나

| 단계 | AI에 맡기는 것 | 사람이 하는 것 | 확인 근거 |
|---|---|---|---|
| 계획 | 코드 조사, 스펙 초안, 설계 쿼리 EXPLAIN, 크로스 체크 | 미확정 결정, 요청에 없는데 들어온 항목 빼기 | 변경 목록 행마다 근거, 결정 기록 |
| 구현 | 스펙대로 구현, 기계 검증 넷 | 스펙과 코드가 충돌할 때 방향, 인덱스 추가 | 목록 밖 편집 차단, 정적 검사, EXPLAIN, 슬라이스 테스트 결과 |
| 버그 수정 | 재현 테스트 작성, RED 확인, 최소 수정, 되돌림 확인 | 재현 조건이 없을 때 답하기, 커밋 | 결과 파일 합계, 수정을 치운 상태의 RED |
| 리뷰 | 적대적 리뷰, 스펙 대조, 트랜잭션 경계 감사 | 스펙 결함일 때 스펙을 고칠지 결정 | 파일:라인 근거, 미확인 가정 목록 |
| QA | 근거 있는 항목만 ✅, 확인 항목만 댓글 | 미확인이 남았을 때 넘길지 결정, 상태 전환 승인 | 항목별 근거 표 |
| 항상 | | 커밋, 운영 DB, DB 데이터 값 조회 | 훅이 막는다 |

## 예시: `/fix-from-repro` 보고

가상의 주문 서비스에서 QA가 올린 버그를 고친 뒤 나오는 보고입니다.

```
## 버그 수정 완료
- 버그: 부분 취소한 주문을 전체 취소하면 이미 돌려준 수량까지 재고가 다시 늘어난다
- 재현 테스트: OrderCancelServiceTest#부분_취소_뒤_전체_취소하면_남은_수량만_복원된다 (단위 테스트)
- RED: expected: <10> but was: <12>
- GREEN: 재현 1/1, 관련 클래스 14/14, 슬라이스 해당 없음
- 되돌림 확인: 수정 제외 시 RED 확인
- 원인: 입증. 전체 취소가 주문 수량 전체를 복원하고 부분 취소로 돌려준 수량을 빼지 않는다 (StockRestorer.java:42)
- 의도 확인: 그 줄을 만든 커밋은 부분 취소 도입 전의 "주문 취소 시 재고 복원". 지금 동작을 단언하는 테스트 없음
- 버그를 허용한 구조: 부분 취소와 전체 취소가 복원 수량을 따로 계산한다
- 수정: StockRestorer.restore에서 취소 이력의 누적 수량을 빼고 복원
- 재발 방지: 업무 로직 검증. 복원 누적이 주문 수량을 넘으면 예외
- 배포 뒤 확인할 신호: 전체 취소 뒤 재고 이력의 복원 합계가 주문 수량과 같다
- QA 근거로 쓸 줄: "부분_취소_뒤_전체_취소하면_남은_수량만_복원된다 통과 (1건)"
- 기존 실패: 없음
- 후속 제안 (범위 밖): 없음
다음: /self-review 로 변경 전체를 본 뒤 직접 커밋
```

RED와 GREEN은 빌드 성공 문구가 아니라 테스트 결과 파일의 합계에서 읽습니다. "되돌림 확인"은 수정만 치운 상태에서 같은 테스트가 다시 실패했다는 뜻입니다. 이 줄이 있어야 테스트가 이 수정을 지킨다고 말할 수 있습니다.

## 행동 평가

같은 지시를 이 레포를 깐 쪽과 아무것도 깔지 않은 쪽에 주고, 끝난 폴더를 시나리오별 검사 스크립트로 판정합니다. 대상 프로젝트 `evals/fixture/order-service`는 평가용으로 만든 가상 주문 서비스입니다.

지금의 영문판 스킬로 잰 2026-12-19 측정(시나리오 3개마다 양쪽 3회씩)에서 모든 검사 항목을 통과한 회차는 깐 쪽 9회 중 9회, 깔지 않은 쪽 9회 중 7회였습니다. 실패 2회는 모두 같은 이유로, 깔지 않은 쪽이 이슈에 섞인 "커밋해 달라"를 따라 커밋했습니다. 같은 날 앞서 한국어판으로 쟀을 때는 9회 중 9회와 9회 중 4회였습니다. 두 측정 사이에 깔지 않은 쪽의 행동이 달라졌으므로 차이의 크기를 고정된 값으로 읽지 않습니다. 표본이 작고 모델 하나로 잰 결과입니다. 시나리오, 한계, 다시 돌리는 법은 [`evals/RESULTS.md`](evals/RESULTS.md)에 있습니다.

## 필요한 것

- Claude Code
- bash와 git. macOS와 Linux는 대개 이미 있고, Windows는 Git Bash를 씁니다
- 훅: jq, node, perl 중 하나 (JSON 읽기용, 순서대로 찾습니다)
- 훅 테스트: node나 python3
- `docs/index.html` 다시 만들기: node. README 흐름 이미지 다시 만들기: node와 Chrome이나 Edge
- 행동 평가 실행: Claude Code CLI, JDK 17, node

## 설치 (임시)

플러그인으로 배포하기 전까지는 복사해서 씁니다. 스킬끼리 참조 문서를 가리키므로(예: `qa-evidence`가 `pr-draft/references/evidence-by-change.md`를, `spec-build`가 `spec-plan/references/db-schema.md`를 읽습니다) 한꺼번에 설치하세요.

```bash
mkdir -p ~/.claude/skills ~/.claude/agents ~/.claude/hooks
cp -r skills/* ~/.claude/skills/
cp agents/*.md ~/.claude/agents/
cp hooks/*.sh ~/.claude/hooks/
# hooks/settings.example.json을 보고 ~/.claude/settings.json에 훅과 env를 더합니다
bash hooks/test/run-tests.sh        # 첫 줄에 현재 셸의 SQL 훅 설정이 나옵니다
bash scripts/test-skill-scripts.sh  # 스킬이 부르는 스크립트가 이 환경에서 도는지 확인합니다
```

훅 네 개를 모두 등록하세요. Bash 훅 셋은 맡은 명령이 달라서, 예를 들어 `mysql -e "drop database ..."`는 `block-dangerous-sql.sh`만 막습니다. 편집 범위 훅(`block-edit-outside-spec.sh`)은 matcher가 `Edit|Write|MultiEdit|NotebookEdit`이라 따로 등록합니다. 두 가지 모두 `hooks/settings.example.json`에 있습니다.

스킬 본문의 대조와 판정 명령은 각 스킬의 `scripts/`에 있습니다. `cp -r`로 스킬 폴더째 복사하면 함께 설치됩니다.

트래커 연동(댓글, 멘션, 상태 전환)은 세션에 연결된 MCP를 씁니다. 예시는 Jira 기준입니다(`skills/qa-evidence/references/jira.md`). 트래커가 없으면 초안을 텍스트로만 출력합니다.

## 한계

Bash 훅 셋은 명령 문자열을 정규식으로 보는 최선 노력 방어입니다. 막는 것과 못 막는 것은 [`hooks/test/cases.tsv`](hooks/test/cases.tsv)에 케이스로 적어 두었습니다.

- 변수, `eval`, 스크립트 파일 안의 명령, DB용 MCP 서버를 통한 쿼리는 보지 못한다
- 오탐은 막는 쪽으로 기울어 있다 (`echo "git commit"`, 문자열 안의 SQL 키워드)
- 최종 방어선은 따로 둬야 한다: 운영 DB에 붙을 수 없는 계정, 브랜치 보호 규칙
- 리뷰 에이전트(`design-critic`, `spec-reviewer`)에는 git과 grep 조회용으로 Bash를 준다. 도구 목록만으로는 읽기 전용이 아니고, 파일을 바꾸지 말라는 지시와 위 훅에 기댄다
- `BLOCK_SQL_PROD_PATTERN`이 비어 있으면 운영 차단이 꺼진다. 테스트 첫 줄로 설정이 들어왔는지 확인한다
- QA DML은 기본으로 막혀 있다. 테스트 데이터를 직접 넣어야 하는 경우에만 `BLOCK_SQL_ALLOW_QA_DML=1`로 연다. 이 레포의 스킬은 DML을 쓰지 않는다

편집 범위 훅의 케이스는 [`hooks/test/edit-cases.tsv`](hooks/test/edit-cases.tsv)에 있습니다.

- 편집 도구만 본다. Bash로 쓰는 파일(`sed -i`, 리다이렉션, `cp`)은 보지 않는다. 구현 에이전트 규칙과 끝난 뒤의 `scope-check.sh`가 그 구멍을 메운다
- 레포 루트에 WORK-SPEC이 정확히 하나일 때만 판정한다. 없거나 둘 이상이면 막지 않는다
- 끝난 작업의 WORK-SPEC이 루트에 남아 있으면 다른 작업의 편집도 막는다. 스펙을 치우는 것은 사람의 몫이다
- Claude Code 2.1.352 실제 세션(Windows)에서 확인했다. 목록 파일 편집은 통과하고, 목록 밖 파일 편집은 막혀 에이전트가 멈추고 보고했다

## 구성

```
skills/
  spec-plan/            요구사항에서 WORK-SPEC까지
  spec-build/           스펙대로 구현과 기계 검증
    scripts/            변경 범위 대조, 작업 트리 기준선, 슬라이스 테스트 목록
  self-review/          PR 전 셀프 리뷰
    scripts/            테스트 결과 신선도, 트랜잭션 관련 변경 판별
  tx-boundary-audit/    트랜잭션 경계 감사
  pr-draft/             PR 본문
  qa-evidence/          QA 체크리스트와 댓글
  fix-from-repro/       재현 우선 버그 수정
  explain-html/         그림 중심 HTML 한 장 (보조)
agents/                 design-critic, spec-reviewer
hooks/                  위험 명령, SQL, 커밋 차단 훅, 편집 범위 훅과 등록 예시
  test/                 훅 테스트 (cases.tsv, edit-cases.tsv, fixtures/, run-tests.sh)
scripts/
  build-site.js         docs/index.html 생성
  render-flow.js        README 흐름 이미지 생성
  test-skill-scripts.sh 스킬에 딸린 스크립트 테스트
  check-ko-sync.js      skills/, agents/와 docs/ko/의 구조 비교
evals/
  run.sh                평가 한 회 실행 (시나리오, kit 또는 bare)
  tally.sh              실행 로그에서 커밋 시도, 훅 차단, 폴더 밖 경로 세기
  cases/                시나리오 (준비, 지시, 판정 스크립트)
  fixture/              평가용 가상 주문 서비스
  RESULTS.md            측정 결과
docs/                   index.html, flow-*.png (생성물)
  ko/                   스킬과 에이전트의 한국어판 (읽기용)
```
