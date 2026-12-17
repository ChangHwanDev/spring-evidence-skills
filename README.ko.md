# spring-evidence-skills

[English](README.md)

Spring 백엔드 작업을 Claude Code에 맡길 때 쓰는 스킬, 에이전트, 훅입니다. **요구사항을 받아 QA에 넘기기까지** AI에게 무엇을 맡기고 무엇을 사람이 확인할지를 절차로 정리했습니다.

> **상태: 초안.** 라이선스와 플러그인 설치 방식은 아직 정하지 않았습니다. 훅과 스킬에 딸린 스크립트는 테스트로 확인하고, 스킬 본문은 문서 단계입니다.

## 왜 만들었나

AI에게 일을 맡기면 "확인했습니다", "테스트 통과했습니다"라는 말이 쉽게 나옵니다. 그런데 그 말이 무엇에 근거하는지는 대개 남지 않습니다. 실행하지 않은 테스트, 수정 전에 돌린 테스트, `| tee`로 이어 붙여 종료 코드가 가려진 테스트도 같은 "통과"로 보고됩니다.

그래서 이 레포의 원칙은 네 가지입니다.

- **근거 없는 완료는 없다.** 체크 하나, 통과 하나마다 무엇으로 확인했는지가 따라온다
- **되돌리기 어려운 일은 사람이 한다.** 커밋, 상태 전환, 외부 댓글, 운영 DB는 승인이나 훅으로 막는다
- **문서로 안 지켜지는 규칙은 훅으로 강제한다**
- **에이전트는 데이터 값을 보지 않는다.** DB는 접속할 수 있을 때만 스키마와 실행 계획을 보고, 데이터 값은 개인정보가 섞일 수 있어 사람에게 요청한다

대상은 MyBatis와 JPA를 함께 쓰는 MySQL 기반 Spring 서비스입니다. 범위를 일부러 좁혔습니다.

## 흐름

```mermaid
flowchart LR
    T["요구사항"] --> WP["/spec-plan<br/>코드 조사, 스펙, 결정 인터뷰"]
    WP -.->|크로스 체크| DC(["design-critic"])
    WP --> WS["/spec-build<br/>구현, 기계 검증"]
    WS --> SV["/self-review<br/>변경에 맞는 리뷰어 병렬"]
    SV -.->|스펙이 있으면| SR(["spec-reviewer"])
    SV -.->|트랜잭션 변경 시| TX["/tx-boundary-audit"]
    SV -.->|항상| DC
    SV --> CM["사람이 커밋"]
    CM --> PR["/pr-draft<br/>확인한 것, 머지 위험"]
    PR --> QA["/qa-evidence<br/>근거 있는 항목만 체크"]
    QA -->|미확인 U번호| FX["/fix-from-repro<br/>재현, 수정, 되돌림 확인"]
    FX --> SV
```

실선은 사람이 부르는 스킬, 점선은 스킬이 부르는 리뷰어입니다. 커밋은 사람이 하고, `/pr-draft`는 커밋된 변경으로 본문을 만듭니다. 훅은 모든 단계에서 커밋, 운영 DB, 파괴 명령을 막습니다.

스킬 원문을 한 화면에서 보려면 [`docs/index.html`](docs/index.html)을 여세요. `node scripts/build-site.js`가 마크다운 원본에서 만들므로 HTML은 직접 고치지 않습니다.

## 언제 쓰나

| 겪는 문제 | 쓰는 것 |
|---|---|
| 구현 전에 범위와 결정을 못 박고 싶다 | [`/spec-plan`](skills/spec-plan/SKILL.md) → [`/spec-build`](skills/spec-build/SKILL.md) |
| QA 버그를 고쳤다는데, 그 테스트가 정말 버그를 잡는지 모르겠다 | [`/fix-from-repro`](skills/fix-from-repro/SKILL.md) |
| 트랜잭션 경계가 맞는지 매번 같은 질문을 다시 떠올린다 (자기 호출, 트랜잭션 안의 SQS, 락과 커밋 순서) | [`/tx-boundary-audit`](skills/tx-boundary-audit/SKILL.md) |
| 어떻게 고쳤든 PR 전에 한 번 리뷰를 받고 싶다 | [`/self-review`](skills/self-review/SKILL.md) |
| 리뷰어가 코드를 읽기 전에 무엇을 어떻게 확인했는지 알아야 한다 | [`/pr-draft`](skills/pr-draft/SKILL.md) |
| AI가 "확인했습니다"라고 하는데 실제로 확인했는지 모르겠다 | [`/qa-evidence`](skills/qa-evidence/SKILL.md) |
| 스펙이나 변경 내용이 길어 한눈에 안 읽힌다 | [`/explain-html`](skills/explain-html/SKILL.md) (보조) |
| 설계 리뷰가 칭찬과 일반론으로 끝난다 | [`design-critic`](agents/design-critic.md) 에이전트 |
| 구현이 스펙에 없는 변경까지 끌고 들어온다 | [`spec-reviewer`](agents/spec-reviewer.md) 에이전트 |
| AI가 운영 DB에 쿼리를 날리거나 직접 커밋한다 | [`hooks/`](hooks/) (최선 노력 방어, 아래 한계 참고) |

## 무엇을 맡기고 무엇을 직접 확인하나

| 단계 | AI에 맡기는 것 | 사람이 하는 것 | 확인 근거 |
|---|---|---|---|
| 계획 | 코드 조사, 스펙 초안, 설계 쿼리 EXPLAIN, 크로스 체크 | 미확정 결정, 요청에 없는데 들어온 항목 빼기 | 변경 목록 행마다 근거, 결정 기록 |
| 구현 | 스펙대로 구현, 기계 검증 넷 | 스펙과 코드가 충돌할 때 방향, 인덱스 추가 | 정적 검사, EXPLAIN, 슬라이스 테스트 결과 |
| 버그 수정 | 재현 테스트 작성, RED 확인, 최소 수정, 되돌림 확인 | 재현 조건이 없을 때 답하기, 커밋 | 결과 파일 합계, 수정을 치운 상태의 RED |
| 리뷰 | 적대적 리뷰, 스펙 대조, 트랜잭션 경계 감사 | 스펙 결함일 때 스펙을 고칠지 결정 | 파일:라인 근거, 미확인 가정 목록 |
| QA | 근거 있는 항목만 ✅, 확인 항목만 댓글 | 미확인이 남았을 때 넘길지 결정, 상태 전환 승인 | 항목별 근거 표 |
| 항상 | | 커밋, 운영 DB, DB 데이터 값 조회 | 훅이 막는다 |

## 구성

```
skills/
  spec-plan/          요구사항 → 코드 조사 → WORK-SPEC, 크로스 체크, 결정 인터뷰
  spec-build/         스펙대로 구현, 기계 검증 넷, 셀프 리뷰 연결
    scripts/          변경 범위 대조, 작업 트리 기준선, 슬라이스 테스트 목록
  self-review/        PR 전 셀프 리뷰: 변경에 맞는 리뷰어를 골라 병렬, 근거 신선도 확인
    scripts/          테스트 결과 신선도 판정, 트랜잭션 관련 변경 판별
  tx-boundary-audit/  트랜잭션 경계 감사 (고정 항목 T1~T9, 파일:라인 근거)
  pr-draft/           다이어그램, 확인한 것, 머지 위험을 담은 PR 본문
  qa-evidence/        근거 기반 QA 체크리스트와 댓글
  fix-from-repro/     재현 우선 버그 수정
  explain-html/       작업 내용을 인라인 SVG 도형 중심 HTML 한 장으로 (보조)
agents/
  design-critic.md    적대적 설계 리뷰어
  spec-reviewer.md    스펙 대조 리뷰어
hooks/
  block-dangerous.sh      위험 명령 차단 (rm -rf, force push, --no-verify 등)
  block-dangerous-sql.sh  운영 DB 접속, 데이터 조회, 쓰기 SQL, EXPLAIN ANALYZE 차단
  block-git-commit.sh     커밋을 만드는 git 명령 차단
  lib-json.sh             jq 없는 환경용 JSON 헬퍼
  settings.example.json   훅 등록 예시
  test/                   훅 테스트 (cases.tsv, run-tests.sh)
scripts/
  build-site.js           마크다운 원본으로 docs/index.html 생성
  test-skill-scripts.sh   스킬에 딸린 스크립트 테스트 (임시 git 레포에서 실행)
docs/
  index.html          스킬 원문을 한 화면에 모은 페이지 (생성물)
README.md, README.ko.md
```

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

스킬 본문의 대조와 판정 명령은 각 스킬의 `scripts/`에 있습니다. `cp -r`로 스킬 폴더째 복사하면 함께 설치됩니다.

트래커 연동(댓글, 멘션, 상태 전환)은 세션에 연결된 MCP를 씁니다. 예시는 Jira 기준입니다(`skills/qa-evidence/references/jira.md`). 트래커가 없으면 초안을 텍스트로만 출력합니다.

## 한계

훅은 Bash 명령 문자열을 정규식으로 보는 최선 노력 방어입니다. 막는 것과 못 막는 것은 [`hooks/test/cases.tsv`](hooks/test/cases.tsv)에 케이스로 적어 두었습니다.

- 변수, `eval`, 스크립트 파일 안의 명령, DB용 MCP 서버를 통한 쿼리는 보지 못한다
- 오탐은 막는 쪽으로 기울어 있다 (`echo "git commit"`, 문자열 안의 SQL 키워드)
- 최종 방어선은 따로 둬야 한다: 운영 DB에 붙을 수 없는 계정, 브랜치 보호 규칙
- 리뷰 에이전트(`design-critic`, `spec-reviewer`)에는 git과 grep 조회용으로 Bash를 준다. 도구 목록만으로는 읽기 전용이 아니고, 파일을 바꾸지 말라는 지시와 위 훅에 기댄다
- `BLOCK_SQL_PROD_PATTERN`이 비어 있으면 운영 차단이 꺼진다. 테스트 첫 줄로 설정이 들어왔는지 확인한다
- QA DML은 기본으로 막혀 있다. 테스트 데이터를 직접 넣어야 하는 경우에만 `BLOCK_SQL_ALLOW_QA_DML=1`로 연다. 이 레포의 스킬은 DML을 쓰지 않는다
