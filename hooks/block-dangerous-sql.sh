#!/bin/bash
#
# MySQL 클라이언트 위험 SQL 차단 PreToolUse(Bash) Hook
#
#   1) 운영 DB 접속 차단: 접속 대상(-h, --host, --login-path, --defaults-file, --defaults-group-suffix, 스키마)이
#      BLOCK_SQL_PROD_PATTERN에 맞으면
#   2) 검사할 수 없는 입력 차단: 파일 리다이렉트(< file.sql), 파이프, SOURCE, mysqlsh -f 로 넣는 SQL은 내용을 볼 수 없다
#   3) EXPLAIN ANALYZE 차단: 쿼리를 실제로 실행한다
#   4) 쓰기, 스키마 변경, 권한, 파일 출력, 서버 설정, ANALYZE TABLE 차단
#      단, BLOCK_SQL_ALLOW_QA_DML=1 이고 접속 대상이 BLOCK_SQL_QA_PATTERN에 맞으면 DML만 허용한다(기본 꺼짐)
#   5) 데이터 조회 차단: 테이블 데이터를 읽는 SELECT와 데이터 덤프는 QA에서도 막는다.
#      QA 데이터에는 운영에서 복사한 개인정보가 섞일 수 있고, 읽은 값은 모델로 넘어간다.
#      데이터 값이 필요하면 사람이 조회해서 필요한 만큼만 전달한다
#   6) 남은 것(SHOW, SHOW CREATE, DESCRIBE, EXPLAIN, INFORMATION_SCHEMA 조회, FROM 없는 SELECT)은 허용
#
# exit 0: 허용, exit 2: 차단. 차단 사유는 stderr로 내보낸다
#
# 설정 (Claude Code를 띄우는 셸의 환경변수나 settings.json의 env)
#   BLOCK_SQL_PROD_PATTERN  운영 접속 대상(호스트, 로그인 경로, 스키마)에 맞는 정규식. 예: 'prod-|10\.0\.12\.'
#   BLOCK_SQL_QA_PATTERN    테스트 데이터를 넣고 지워도 되는 접속 대상의 정규식. 예: 'qa-'. 비우면 DML도 전부 차단
#   둘 다 명령 전체가 아니라 접속 대상에만 적용한다. 대상을 명령에 안 적으면(기본 접속) 운영 차단도 걸리지 않는다
#   설정이 실제로 들어왔는지는 hooks/test/run-tests.sh 의 첫 줄 출력으로 확인한다
#
# 한계: 최선 노력 방어다. DB용 MCP 서버, 애플리케이션 코드, 변수에 담긴 SQL은 보지 못한다.
#       최종 방어선은 DB 계정 권한(운영 계정을 쓰지 않는 것)이다.
#
# 배경: 에이전트는 "확인해 보겠다"며 운영에 SELECT를 스스로 돌린다. 인덱스를 못 타는 조회 하나가
#       운영 DB를 오래 붙잡을 수 있고, 결과에는 개인정보가 섞인다. 사람이 시키지 않은 조회라서
#       운영은 조회도 막고, 에이전트는 스키마와 실행 계획만 본다. 데이터 값이 필요하면 사람에게 요청한다.
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

COMMAND=$(extract_command "$INPUT")
if [[ $? -ne 0 ]]; then
    echo "⚠️  JSON 파서를 찾지 못해 원본 입력 전체를 검사합니다 (과차단 가능)." >&2
fi
[[ -z "$COMMAND" ]] && exit 0

CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')
CLIENT='(mysql|mysqlsh|mariadb|mysqldump)(\.exe)?'

# MySQL 클라이언트 호출이 아니면 통과
if ! printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])${CLIENT}([[:space:]]|$)"; then
    exit 0
fi

block() {
    echo >&2 "⛔ BLOCKED: $1"
    echo >&2 "  명령어: ${COMMAND}"
    exit 2
}

# 접속 대상: -h host, --host, --login-path, -D/--database 스키마, user@host (mysqlsh URI),
# 설정 파일로 대상을 정하는 --defaults-file, --defaults-extra-file, --defaults-group-suffix
# 운영과 QA 판단은 명령 전체가 아니라 이 값에만 한다. 테이블 이름(product 등)에 걸리지 않게 하기 위해서다.
TARGET=$(printf '%s' "$CMD" | grep -oE "(-h[[:space:]]*|--host[=[:space:]]+|--login-path[=[:space:]]+|--defaults-(file|extra-file|group-suffix)[=[:space:]]+|-D[[:space:]]*|--database[=[:space:]]+|@)[^[:space:]\"';]+" | tr '\n' ' ')

# ── 1. 운영 DB 차단 ───────────────────────────────────────────────────
if [[ -n "$BLOCK_SQL_PROD_PATTERN" && -n "$TARGET" ]] && printf '%s' "$TARGET" | grep -qiE -e "$BLOCK_SQL_PROD_PATTERN"; then
    block "운영 DB 접속은 막혀 있습니다. 조회도 QA에서만 합니다."
fi

# QA DML 허용은 꺼져 있는 것이 기본이다. 테스트 데이터를 직접 넣고 지워야 하는 사람만 켠다.
# 이 레포의 스킬은 DML을 쓰지 않는다.
IS_QA_TARGET=false
if [[ "$BLOCK_SQL_ALLOW_QA_DML" == "1" && -n "$BLOCK_SQL_QA_PATTERN" && -n "$TARGET" ]] \
   && printf '%s' "$TARGET" | grep -qiE -e "$BLOCK_SQL_QA_PATTERN"; then
    IS_QA_TARGET=true
fi

# ── 2. 내용을 볼 수 없는 입력 (QA 대상도 예외 없음) ───────────────────
# heredoc(<<)은 내용이 명령에 들어 있으므로 검사할 수 있다. 파일 리다이렉트와 파이프 입력은 못 본다.
# 따옴표 안(SQL의 <=, <> 등)과 heredoc 본문은 리다이렉트가 아니므로 지우고 본다
REDIR=$(printf '%s' "$CMD" | sed -E "s/\"[^\"]*\"//g; s/'[^']*'//g")
REDIR="${REDIR%%<<*}"
if printf '%s' "$REDIR" | grep -qE "\|[[:space:]]*${CLIENT}([[:space:]]|$)" \
   || printf '%s' "$REDIR" | grep -qE "${CLIENT}[^;&|]*<[[:space:]]*[^<([:space:]]"; then
    block "파일이나 파이프로 넣는 SQL은 내용을 검사할 수 없습니다. -e 나 heredoc 으로 넘기세요."
fi

# mysqlsh 의 -f / --file 도 파일 내용을 실행한다 (mysql 의 -f 는 --force 라서 mysqlsh 일 때만 본다)
if printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])mysqlsh(\.exe)?([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qE "[[:space:]](-f|--file)([[:space:]]|=)"; then
    block "파일로 넣는 SQL은 내용을 검사할 수 없습니다. -e 나 heredoc 으로 넘기세요."
fi

# MySQL 실행 주석(/*! ... */)은 주석이 아니라 실행된다
if printf '%s' "$CMD" | grep -qE '/\*!'; then
    block "MySQL 실행 주석(/*! */)은 안의 SQL이 실행됩니다."
fi

# 단어 경계. macOS 기본 sed와 grep은 \b 를 지원하지 않아 직접 쓴다(대문자로 바꾼 뒤 비교한다)
L='(^|[^A-Z0-9_])'
R='([^A-Z0-9_]|$)'

# SQL 정규화
#   대문자, /* */ 주석 제거
#   -e / --execute 를 문장 구분자로 본다 (-e 를 여러 번 주는 경우. -e"..." 처럼 붙여 쓰거나 -Nse 처럼 합친 옵션도)
#   \G, \g 도 mysql 클라이언트의 문장 끝이다
#   SHOW CREATE 는 조회다
#   EXPLAIN UPDATE/DELETE/INSERT 는 실행 계획만 보고 실행하지 않는다
SQL=$(printf '%s' "$CMD" | tr '[:lower:]' '[:upper:]' \
      | sed -E 's#/\*([^*]|\*+[^*/])*\*+/# #g' \
      | sed -E "s/(^|[[:space:]])(-[A-Z]*E|--EXECUTE)([[:space:]]+|=|[\"'])/ ; /g" \
      | sed -E 's/\\G/ ; /g' \
      | sed -E 's/SHOW[[:space:]]+CREATE/SHOW_CREATE/g' \
      | sed -E 's/(^|[^A-Z0-9_])EXPLAIN([[:space:]]+FORMAT=[A-Z]+)?[[:space:]]+(UPDATE|DELETE|INSERT|REPLACE)([^A-Z0-9_]|$)/\1EXPLAIN_\3\4/g')

# ── 3. EXPLAIN ANALYZE ────────────────────────────────────────────────
if printf '%s' "$SQL" | grep -qE "${L}EXPLAIN[[:space:]]+ANALYZE${R}"; then
    block "EXPLAIN ANALYZE는 쿼리를 실제로 실행합니다. EXPLAIN만 쓰세요."
fi

# ── 4. 쓰기와 위험 명령 ───────────────────────────────────────────────
# 구분자는 `::`. 패턴 안에 `|`가 들어가서다.
DML_RULES=(
    "${L}DELETE[[:space:]]::DELETE (데이터 삭제)"
    "${L}UPDATE[[:space:]]::UPDATE (데이터 수정)"
    "${L}INSERT[[:space:]]::INSERT (데이터 삽입)"
)
OTHER_RULES=(
    "${L}REPLACE[[:space:]]+(INTO[[:space:]])?::REPLACE (데이터 교체)"
    "${L}DROP[[:space:]]::DROP (객체 삭제)"
    "${L}ALTER[[:space:]]::ALTER (스키마 변경)"
    "${L}TRUNCATE[[:space:]]::TRUNCATE (테이블 전체 삭제)"
    "${L}RENAME[[:space:]]::RENAME (객체 이름 변경)"
    "${L}CREATE[[:space:]]::CREATE (객체 생성)"
    "${L}GRANT[[:space:]]::GRANT (권한 부여)"
    "${L}REVOKE[[:space:]]::REVOKE (권한 회수)"
    "LOAD[[:space:]]+DATA::LOAD DATA (외부 데이터 로드)"
    "INTO[[:space:]]+(OUTFILE|DUMPFILE)::INTO OUTFILE/DUMPFILE (파일 출력)"
    "${L}SET[[:space:]]+(@@)?(GLOBAL|PERSIST|PERSIST_ONLY)${R}::서버 설정 변경"
    "SET[[:space:]]+@@(GLOBAL|PERSIST)::서버 설정 변경"
    "${L}FLUSH[[:space:]]::FLUSH (캐시, 로그 초기화)"
    "${L}KILL[[:space:]]::KILL (세션 종료)"
    "${L}CALL[[:space:]]::CALL (프로시저 호출)"
    "${L}OPTIMIZE[[:space:]]+TABLE::OPTIMIZE TABLE (테이블 재작성)"
    "${L}LOCK[[:space:]]+TABLES?${R}::LOCK TABLES"
    "${L}(ANALYZE|REPAIR)[[:space:]]+(NO_WRITE_TO_BINLOG[[:space:]]+|LOCAL[[:space:]]+)?TABLE::ANALYZE TABLE, REPAIR TABLE (통계나 테이블을 바꾼다)"
    "${L}HANDLER[[:space:]]::HANDLER (테이블 데이터 직접 읽기)"
    "${L}PROCESSLIST${R}::PROCESSLIST (실행 중 쿼리 본문, 바인딩 값 노출)"
)

check_rules() {
    local rule pattern description
    for rule in "$@"; do
        pattern="${rule%%::*}"
        description="${rule##*::}"
        if printf '%s' "$SQL" | grep -qE -e "$pattern"; then
            block "SQL ${description}"
        fi
    done
}

check_rules "${OTHER_RULES[@]}"
if [[ "$IS_QA_TARGET" != "true" ]]; then
    check_rules "${DML_RULES[@]}"
fi

# ── 5. 데이터 조회 ────────────────────────────────────────────────────
# 데이터 덤프 (스키마만 뽑는 --no-data, -d 는 허용)
if printf '%s' "$CMD" | grep -qE "(^|[;&|(\`\"'[:space:]/])mysqldump(\.exe)?([[:space:]]|$)" \
   && ! printf '%s' "$CMD" | grep -qE "[[:space:]](--no-data|-d)([[:space:]]|$)"; then
    block "데이터 덤프는 막혀 있습니다. 스키마만 필요하면 --no-data 를 붙이세요."
fi

# 문장 단위로 본다. EXPLAIN 으로 시작하는 문장은 안의 SELECT(서브쿼리 포함)를 실행하지 않는다.
# INFORMATION_SCHEMA 는 메타데이터라 허용한다. PERFORMANCE_SCHEMA 는 쿼리 본문(바인딩 값)이 남아 허용하지 않는다.
META=$(printf '%s' "$SQL" | sed -E 's/(FROM|JOIN)[[:space:]]+`?INFORMATION_SCHEMA([^A-Z0-9_]|$)/\1_META\2/g')
IFS=';' read -r -a STMTS <<< "$META"
for st in "${STMTS[@]}"; do
    # MySQL 8 의 TABLE 문 (TABLE t 는 SELECT * FROM t 와 같다). 문장 첫머리일 때만
    if printf '%s' "$st" | grep -qE "^[[:space:]]*[\"']?[[:space:]]*TABLE[[:space:]]+[A-Z_\`]"; then
        block "테이블 데이터 조회(TABLE 문)는 막혀 있습니다."
    fi
    # SOURCE 파일, \. 파일 은 파일 내용을 실행한다. source 라는 컬럼 이름과 구분하려고 문장 첫머리일 때만 본다
    if printf '%s' "$st" | grep -qE '^[[:space:]]*["'"'"']?[[:space:]]*(SOURCE[[:space:]]|\\\.)'; then
        block "SOURCE 로 실행하는 파일은 내용을 검사할 수 없습니다."
    fi
    # INFORMATION_SCHEMA 뒤에 쉼표로 다른 테이블을 붙이는 조인 (FROM INFORMATION_SCHEMA.TABLES t, users u)
    # FROM 절(다음 WHERE, GROUP, ORDER, HAVING, LIMIT 전까지)에 쉼표가 있으면 막는다. WHERE 안의 IN 목록 쉼표는 보지 않는다
    if [[ "$st" == *FROM_META* ]]; then
        from_clause=$(printf '%s' "${st#*FROM_META}" | sed -E 's/[[:space:]](WHERE|GROUP|ORDER|HAVING|LIMIT)[[:space:]].*$//')
        if [[ "$from_clause" == *,* ]]; then
            block "INFORMATION_SCHEMA와 다른 테이블을 쉼표로 묶은 조회는 막혀 있습니다."
        fi
    fi
    # 문장 안에서 SELECT 앞에 EXPLAIN 이 있으면 계획만 보는 문장이다
    before_select="${st%%SELECT*}"
    if [[ "$before_select" != "$st" ]] && ! printf '%s' "$before_select" | grep -qE "${L}EXPLAIN(_[A-Z]+)?${R}"; then
        if printf '%s' "$st" | grep -qE "${L}SELECT${R}.*${L}(FROM|JOIN)([[:space:]]|\`|\()"; then
            block "테이블 데이터 조회는 막혀 있습니다. 에이전트는 스키마와 실행 계획(EXPLAIN)만 봅니다. 데이터 값이 필요하면 사용자에게 요청하세요."
        fi
    fi
done

# ── 6. 남은 것은 허용 ─────────────────────────────────────────────────
exit 0
