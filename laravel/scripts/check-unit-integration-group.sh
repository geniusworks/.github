#!/usr/bin/env bash
# Keeps the per-PR Unit lane fast: any tests/Unit file that boots the database
# via a Laravel testing trait (RefreshDatabase / DatabaseMigrations /
# DatabaseTransactions / DatabaseTruncation / LazilyRefreshDatabase) must carry a
# class-level #[Group('integration')] so CI's `--exclude-group integration` shifts
# the whole class to the push-only lane. Fails when a DB-bound Unit test is added
# without the tag.
#
# Usage: check-unit-integration-group.sh [project-root]
# The project root defaults to the parent of this script's directory.
set -euo pipefail

cd "${1:-$(dirname "$0")/..}"

if [[ ! -d tests/Unit ]]; then
    echo "Unit integration tagging OK: no tests/Unit directory."
    exit 0
fi

# Unit test files that boot the database. Anchored to `use` statements (import or
# in-class trait use) so a trait merely named in a comment/docblock doesn't count.
db_bound=$(
    grep -rlE '^[[:space:]]*use .*\b(RefreshDatabase|DatabaseMigrations|DatabaseTransactions|DatabaseTruncation|LazilyRefreshDatabase)\b' \
        tests/Unit --include='*.php' | sort || true
)

count=0
offenders=""
while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    count=$((count + 1))
    # Require the attribute at class level (column 0). A method-level tag would let
    # --exclude-group skip only that method, leaving the class's other DB-bound
    # methods on the per-PR lane: the exact gap this guard closes.
    if ! grep -qE "^#\[Group\('integration'\)\]|^ \* @group integration" "$f"; then
        offenders="$offenders  $f"$'\n'
    fi
done <<< "$db_bound"

if [[ -n "$offenders" ]]; then
    echo "ERROR: tests/Unit files boot the database without a class-level #[Group('integration')]." >&2
    echo "Add the group so they run on the push-only lane (not every PR), or move them to tests/Feature:" >&2
    printf '%s' "$offenders" >&2
    exit 1
fi

echo "Unit integration tagging OK: $count DB-bound Unit file(s), all tagged #[Group('integration')]."
