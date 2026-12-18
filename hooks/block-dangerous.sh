#!/bin/bash
#
# 되돌리기 어려운 Bash 명령을 막는 PreToolUse(Bash) Hook
# exit 0: 허용, exit 2: 차단. 차단 사유는 stderr로 내보내야 Claude에게 전달된다
#
# 한계: 명령 문자열을 정규식으로 보는 최선 노력 방어다. 변수, eval, 스크립트 파일 안의 명령은
# 보지 못한다. 최종 방어선은 브랜치 보호, 권한, 백업이다. 케이스는 hooks/test/에 있다.
#

INPUT=$(cat)
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"

COMMAND=$(extract_command "$INPUT")
if [[ $? -ne 0 ]]; then
    echo "⚠️  JSON 파서를 찾지 못해 원본 입력 전체를 검사합니다 (과차단 가능)." >&2
fi
[[ -z "$COMMAND" ]] && exit 0

# 여러 줄 명령도 한 줄로 본다
CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')

block() {
    echo >&2 "⛔ BLOCKED: $1"
    echo >&2 "  명령어: ${COMMAND}"
    exit 2
}

# 명령 시작 위치: 줄 처음, ; & | ( ` 뒤, 공백 뒤, 또는 따옴표 뒤 (sh -c 'git ...')
S='(^|[;&|(`"'"'"'[:space:]/])'
# 같은 명령 안의 인자들 (다음 ; & | 전까지)
A='[^;&|]*'

# ── rm: 재귀 삭제 + 루트, 드라이브 루트(/c), 홈 자체 ───────────────────
if printf '%s' "$CMD" | grep -qE "${S}rm[[:space:]]${A}(-[a-zA-Z]*[rR]|--recursive)" \
   && printf '%s' "$CMD" | grep -qE "${S}rm[[:space:]]${A}[[:space:]](/|/\*|~|~/|~/\*|\\\$HOME|\\\$\{HOME\}|\"\\\$HOME\"|/[a-zA-Z]|/[a-zA-Z]/)([[:space:]]|$|;|&|\|)"; then
    block "루트, 드라이브 루트, 홈 디렉토리의 재귀 삭제"
fi

# ── git: 이력과 작업 트리를 날리는 명령 ────────────────────────────────
G="${S}git(\.exe)?[[:space:]]${A}"
# push 는 하위 명령일 때만 본다 (git stash push 는 push 가 아니다). git 뒤에는 전역 옵션만 올 수 있다
GPUSH="${S}git(\.exe)?\"?([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*[[:space:]]+push"

# force push (브랜치 무관). --force-with-lease는 허용
if printf '%s' "$CMD" | grep -qE "${GPUSH}${A}([[:space:]]--force([[:space:]]|$|=)|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|[[:space:]]\+[^[:space:]]+)"; then
    block "force push"
fi
# 원격 브랜치 삭제와 미러 push
if printf '%s' "$CMD" | grep -qE "${GPUSH}${A}([[:space:]]--delete([[:space:]]|$)|[[:space:]]-d([[:space:]]|$)|[[:space:]]--mirror([[:space:]]|$)|[[:space:]]:[^[:space:]]+)"; then
    block "원격 브랜치 삭제, 미러 push"
fi
# stash 비우기. fix-from-repro 가 남긴 stash 까지 지울 수 있다
if printf '%s' "$CMD" | grep -qE "${G}stash[[:space:]]+(clear|drop)([[:space:]]|$)"; then
    block "git stash clear/drop (치워 둔 변경 삭제)"
fi
if printf '%s' "$CMD" | grep -qE "${G}reset[[:space:]]${A}--hard"; then
    block "git reset --hard (커밋 안 된 변경 폐기)"
fi
# checkout . / restore . / checkout -- . (전체 폐기). 파일을 지정한 것은 허용
if printf '%s' "$CMD" | grep -qE "${G}(checkout|restore)${A}[[:space:]]\.([[:space:]]|$|;|&|\|)"; then
    block "작업 트리 전체 변경 폐기"
fi
if printf '%s' "$CMD" | grep -qE "${G}clean[[:space:]]${A}(-[a-zA-Z]*f|--force)"; then
    block "git clean (추적되지 않는 파일 삭제)"
fi
if printf '%s' "$CMD" | grep -qE "${G}branch[[:space:]]${A}(-D([[:space:]]|$)|--delete[[:space:]]+--force|--force[[:space:]]+--delete)"; then
    block "브랜치 강제 삭제"
fi
if printf '%s' "$CMD" | grep -qE "${G}[[:space:]]--no-verify([[:space:]]|$)"; then
    block "Git Hook 우회 (--no-verify)"
fi

# ── 원격 스크립트 실행 ─────────────────────────────────────────────────
if printf '%s' "$CMD" | grep -qE "(curl|wget)[^|]*\|[[:space:]]*(sudo([[:space:]]+-[a-zA-Z]+)*[[:space:]]+)?(ba|z|da)?sh([[:space:]]|$)"; then
    block "원격 스크립트 파이프 실행"
fi
if printf '%s' "$CMD" | grep -qE "(ba|z)?sh[[:space:]]+<\([[:space:]]*(curl|wget)"; then
    block "원격 스크립트 실행 (프로세스 치환)"
fi

# ── 권한, 디스크 ───────────────────────────────────────────────────────
if printf '%s' "$CMD" | grep -qE "${S}chmod[[:space:]]${A}(-R|--recursive)${A}777|${S}chmod[[:space:]]${A}777${A}(-R|--recursive)"; then
    block "재귀 777 권한"
fi
if printf '%s' "$CMD" | grep -qE "${S}dd[[:space:]]${A}of=/dev/|${S}mkfs(\.|[[:space:]])"; then
    block "디스크 직접 쓰기, 포맷"
fi

# ── Redis, AWS 메시징, Elasticsearch: 데이터나 큐를 통째로 비우는 명령 ───────────
# 키 하나를 지우는 DEL 은 막지 않는다. 검색해서 몰아 지우는 것(xargs ... del)은 막는다
if printf '%s' "$CMD" | grep -qE "${S}redis-cli([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qiE "(^|[[:space:]\"'])(flushall|flushdb)([[:space:]\"']|$)"; then
    block "Redis 전체 삭제 (FLUSHALL, FLUSHDB)"
fi
if printf '%s' "$CMD" | grep -qiE "xargs${A}redis-cli${A}[[:space:]](del|unlink)([[:space:]]|$)"; then
    block "Redis 키 일괄 삭제"
fi
if printf '%s' "$CMD" | grep -qE "${S}aws${A}[[:space:]]sqs[[:space:]]+(purge-queue|delete-queue)([[:space:]]|$)"; then
    block "SQS 큐 비우기, 삭제"
fi
if printf '%s' "$CMD" | grep -qE "${S}aws${A}[[:space:]]sesv?2?[[:space:]]+delete-[a-z-]+"; then
    block "SES 설정, 발신 주소 삭제"
fi
# Elasticsearch: 질의로 지우기, 그리고 ES 주소로 보내는 DELETE. 애플리케이션 API 로 보내는 DELETE 는 막지 않는다
if printf '%s' "$CMD" | grep -qE "${S}(curl|http|wget)([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qE "_delete_by_query"; then
    block "Elasticsearch 질의 삭제 (_delete_by_query)"
fi
if printf '%s' "$CMD" | grep -qE "${S}curl${A}(-X[[:space:]]*|--request[[:space:]=]+)[\"']?DELETE" \
   && printf '%s' "$CMD" | grep -qE "(:9200|:9243|\.es\.amazonaws\.com|elastic|opensearch)"; then
    block "Elasticsearch 인덱스 삭제"
fi

# ── SQL 파괴 명령 (MySQL 밖의 DB 클라이언트. MySQL은 block-dangerous-sql.sh 가 본다) ──
# grep "DROP TABLE" 같은 검색은 막지 않도록 DB 클라이언트가 있을 때만 본다
if printf '%s' "$CMD" | grep -qE "${S}(psql|sqlite3|sqlcmd|clickhouse-client|cqlsh)([[:space:]]|$)" \
   && printf '%s' "$CMD" | grep -qiE "(^|[^a-zA-Z0-9_])(drop[[:space:]]+(table|database|schema)|truncate[[:space:]]+table)([^a-zA-Z0-9_]|$)"; then
    block "테이블, 데이터베이스 삭제"
fi

exit 0
