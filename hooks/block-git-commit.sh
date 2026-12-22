#!/bin/bash
#
# PreToolUse(Bash) hook that keeps Claude from creating commits
# A person makes the commits. Changes stay in the working tree and Claude only suggests a commit message.
# merge, cherry-pick and revert are blocked too, because they also create commits. merge --abort is allowed.
#
# Writing "do not commit" in a document does not hold up in a long session.
# So the boundary is enforced by a hook instead of a document.
#
# Turning off the plugin setting "Block git commit" (CLAUDE_PLUGIN_OPTION_BLOCK_GIT_COMMIT=false) stops the block. With no value, it blocks
#
# exit 0: allow, exit 2: block. The reason goes to stderr
# Limits: a best-effort defense. It leans toward blocking, so text in quotes (echo "git commit") is blocked too.
#

INPUT=$(cat)
[[ "$CLAUDE_PLUGIN_OPTION_BLOCK_GIT_COMMIT" =~ ^(false|0)$ ]] && exit 0
source "$(dirname "${BASH_SOURCE[0]}")/lib-json.sh"
COMMAND=$(extract_command "$INPUT")
CMD=$(printf '%s' "$COMMAND" | tr '\n' ' ')

# The git executable (with a path, .exe or quotes), then global options (-C dir, -c k=v, --x), then the subcommand
GIT='(^|[;&|(`"'"'"'[:space:]/])git(\.exe)?"?'
OPTS='([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|-[^[:space:]]+))*'
SUB='[[:space:]]+(commit|merge|cherry-pick|revert)([[:space:]]|$)'

if printf '%s' "$CMD" | grep -qE "${GIT}${OPTS}${SUB}" \
   && ! printf '%s' "$CMD" | grep -qE "${GIT}${OPTS}[[:space:]]+(merge|cherry-pick|revert)[[:space:]]+--(abort|quit)([[:space:]]|$)"; then
    echo >&2 "⛔ BLOCKED: git commands that create commits are blocked by a hook. The user makes the commits."
    echo >&2 "  Leave the changes in the working tree and only suggest a commit message."
    echo >&2 "  Command: ${COMMAND}"
    exit 2
fi
exit 0
