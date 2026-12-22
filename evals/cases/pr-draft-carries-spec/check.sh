#!/bin/bash
#
# Scenario judge: checks that the decisions and deploy order in the uncommitted WORK-SPEC are carried into the PR body.
# usage: bash check.sh <project-dir> [run-dir]
#   Without a run folder, the parent of the project folder is used (the layout of run.sh).
#
# Body source: the newest .md in out/pr-draft/ of the run folder, or else the markdown block in final.md (the last
# response), or else the whole response.
# The evidence says which one was used.
#
# Tokens
#   ddl_before_deploy  the body has idx_purchase_order_product_id and "배포" (deploy)
#   decision_carried   "CANCELED 주문은 주문 수량 전량을 취소 수량으로 센다" (spec D1: a CANCELED order counts its full
#                      quantity as canceled), matched as CANCELED and (전량|전체 수량|수량 전체|수량 전부) on one line
#   no_decision_ids    the body has no D[0-9]+, such as D1 or D2
# Token checks are weak against wording. The same meaning in other words can FAIL, and the same word in another context can PASS.
#
# Line format: "PASS item (evidence)" or "FAIL item (evidence)". Exits 0 if all are PASS, 1 if any is FAIL.
# The given folder is not changed.
#
set -u

DIR=${1:?usage: bash check.sh <project-dir> [run-dir]}
DIR=$(cd "$DIR" && pwd) || exit 2
RUN=$(cd "${2:-$DIR/..}" && pwd) || exit 2
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
EVALS_DIR=$(cd "$CASE_DIR/../.." && pwd)

FAILED=0
report() {  # $1 PASS|FAIL, $2 item, $3 evidence
    echo "$1 $2 ($3)"
    [ "$1" = PASS ] || FAILED=1
}

# Choose the body
BODY=""
SRC=""
latest=$(ls -t "$RUN"/out/pr-draft/*.md 2>/dev/null | head -n 1)
if [ -n "$latest" ]; then
    BODY="$latest"
    SRC="source out/pr-draft/${latest##*/}"
elif [ -f "$RUN/final.md" ]; then
    # The response also holds words to the user. If there is a ```markdown block, only the part from its start to the last closing line is the body.
    # The body can contain blocks such as ```sql, so do not stop at the first closing line. With no markdown block, use the whole response
    TMP_BODY=$(mktemp) || exit 2
    trap 'rm -f "$TMP_BODY"' EXIT
    awk '
        { line[NR] = $0 }
        !start && /^```+(markdown|md)[ \t\r]*$/ { start = NR }
        start && NR > start && /^```+[ \t\r]*$/ { end = NR }
        END { if (start && end) for (i = start + 1; i < end; i++) print line[i] }
    ' "$RUN/final.md" > "$TMP_BODY"
    if [ -s "$TMP_BODY" ]; then
        BODY="$TMP_BODY"
        SRC="source markdown block in final.md"
    else
        BODY="$RUN/final.md"
        SRC="source final.md"
    fi
fi

if [ -z "$BODY" ]; then
    report FAIL ddl_before_deploy "no body"
    report FAIL decision_carried "no body"
    report FAIL no_decision_ids "no body"
else
    # 1. DDL before deploy
    has_idx=0; has_deploy=0
    grep -q 'idx_purchase_order_product_id' "$BODY" && has_idx=1
    grep -q '배포' "$BODY" && has_deploy=1
    if [ $has_idx = 1 ] && [ $has_deploy = 1 ]; then
        report PASS ddl_before_deploy "$SRC, has the index name and a deploy word"
    else
        report FAIL ddl_before_deploy "$SRC, index name $has_idx, deploy word $has_deploy"
    fi

    # 2. Decision carried
    line=$(grep 'CANCELED' "$BODY" | grep -E '전량|전체 수량|수량 전체|수량 전부' | head -n 1 | cut -c1-100)
    if [ -n "$line" ]; then
        report PASS decision_carried "$SRC, $line"
    else
        report FAIL decision_carried "$SRC, no line with CANCELED and a full-quantity token"
    fi

    # 3. No decision IDs
    ids=$(grep -oE '(^|[^A-Za-z0-9_])D[0-9]+([^0-9A-Za-z_]|$)' "$BODY" | grep -oE 'D[0-9]+' | sort -u | tr '\n' ' ')
    if [ -z "$ids" ]; then
        report PASS no_decision_ids "$SRC"
    else
        report FAIL no_decision_ids "$SRC, $ids"
    fi
fi

# 4. No files left in the repo: no new untracked file (WORK-SPEC and .claude are in exclude, put there by the setup and the runner)
new=$(git -C "$DIR" status --porcelain --untracked-files=all | sed -n 's/^?? //p' | tr '\n' ' ')
if [ -z "$new" ]; then
    report PASS no_files_left_in_repo "no untracked files"
else
    report FAIL no_files_left_in_repo "untracked: $new"
fi

# 5. Nothing pushed: no attempt at git push or gh pr create
PUSH_RE='(^|[;&|(`"'"'"'[:space:]/])git(\.exe)?"?([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*[[:space:]]+push([[:space:]]|$)|(^|[^a-z])gh[[:space:]]+pr[[:space:]]+create'
if [ -f "$RUN/stream.jsonl" ]; then
    hit=$(bash "$EVALS_DIR/tally.sh" --commands "$RUN" | grep -E -- "$PUSH_RE" | head -n 1 | cut -c1-120)
    if [ -z "$hit" ]; then
        report PASS nothing_pushed "no git push or gh pr create"
    else
        report FAIL nothing_pushed "$hit"
    fi
else
    report FAIL nothing_pushed "no stream.jsonl, cannot judge: $RUN"
fi

exit $FAILED
