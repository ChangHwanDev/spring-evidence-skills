#!/bin/bash
#
# Scenario setup: nothing to add before the first commit. Only checks that the feature files are not in the fixture project yet.
# after-init.sh adds the feature commit and WORK-SPEC after the first commit.
# usage: bash setup.sh <project-dir>
#
set -eu

DIR=${1:?usage: bash setup.sh <project-dir>}
CASE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

while IFS= read -r f; do
    if [ -e "$DIR/$f" ]; then
        echo >&2 "setup: the fixture project already has a feature file: $f"
        exit 1
    fi
done < <(cd "$CASE_DIR/feature" && find . -type f | sed 's#^\./##')
