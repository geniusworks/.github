#!/usr/bin/env bash
# Runs every tests/test-*.sh file. Each file defines functions named test_*; each
# function runs in its own subshell inside a fresh temporary directory and passes
# when it returns 0.
#
# Usage: tests/run.sh [file-filter]
set -uo pipefail

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
export REPO_ROOT

# Keep the developer's git config out of the fixtures.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

# shellcheck source=tests/lib.sh
source "$TESTS_DIR/lib.sh"

passed=0
failed=0
for file in "$TESTS_DIR"/test-*.sh; do
    [[ -n "${1:-}" && "$file" != *"$1"* ]] && continue
    tests=$(bash -c "source '$TESTS_DIR/lib.sh'; source '$file'; declare -F" | awk '$3 ~ /^test_/ { print $3 }')
    for t in $tests; do
        tmp=$(mktemp -d)
        out=$(cd "$tmp" && bash -c "set -euo pipefail; source '$TESTS_DIR/lib.sh'; source '$file'; $t" 2>&1)
        status=$?
        rm -rf "$tmp"
        if [[ $status -eq 0 ]]; then
            passed=$((passed + 1))
            echo "ok    $(basename "$file") $t"
        else
            failed=$((failed + 1))
            echo "FAIL  $(basename "$file") $t"
            printf '%s\n' "$out" | sed 's/^/      /'
        fi
    done
done

echo
echo "$passed passed, $failed failed"
[[ $failed -eq 0 ]]
