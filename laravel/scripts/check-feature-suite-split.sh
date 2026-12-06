#!/usr/bin/env bash
# Verifies that the Feature-* shard suites in phpunit.xml (or phpunit.xml.dist)
# cover every top-level entry in tests/Feature exactly once. Fails when a new
# directory or root-level test file is added without assigning it to a shard,
# when an entry is listed in more than one shard, or when a shard names an entry
# that no longer exists.
#
# Usage: check-feature-suite-split.sh [project-root]
# The project root defaults to the parent of this script's directory.
# SHARD_PREFIX (default "Feature-") selects which <testsuite> names count as shards.
set -euo pipefail

cd "${1:-$(dirname "$0")/..}"
prefix="${SHARD_PREFIX:-Feature-}"

config=phpunit.xml
[[ -f "$config" ]] || config=phpunit.xml.dist
if [[ ! -f "$config" ]]; then
    echo "ERROR: no phpunit.xml or phpunit.xml.dist found." >&2
    exit 1
fi

# Entries declared in the shard suites (directories and files), trailing slashes removed.
declared=$(
    awk -v p="<testsuite name=\"$prefix" 'index($0, p) { on = 1 } on { print } /<\/testsuite>/ { on = 0 }' "$config" |
        grep -oE '<(directory|file)[^>]*>[^<]+' |
        sed -E 's/<(directory|file)[^>]*>//; s#/+$##; s#^\./##' |
        sort || true
)

if [[ -z "$declared" ]]; then
    echo "ERROR: no <testsuite name=\"$prefix...\"> shards found in $config." >&2
    exit 1
fi

# Actual top-level entries under tests/Feature.
actual=$(
    find tests/Feature -mindepth 1 -maxdepth 1 \( -type d -o -name '*Test.php' \) 2>/dev/null | sort
)

status=0

dupes=$(printf '%s\n' "$declared" | uniq -d)
if [[ -n "$dupes" ]]; then
    echo "ERROR: listed in more than one $prefix* shard:" >&2
    echo "$dupes" >&2
    status=1
fi

unique=$(printf '%s\n' "$declared" | uniq)

missing=$(comm -23 <(printf '%s\n' "$actual" | grep -v '^$' || true) <(printf '%s\n' "$unique"))
if [[ -n "$missing" ]]; then
    echo "ERROR: present in tests/Feature but not assigned to any $prefix* shard in $config:" >&2
    echo "$missing" >&2
    status=1
fi

stale=$(comm -13 <(printf '%s\n' "$actual" | grep -v '^$' || true) <(printf '%s\n' "$unique"))
if [[ -n "$stale" ]]; then
    echo "ERROR: declared in a $prefix* shard but missing on disk:" >&2
    echo "$stale" >&2
    status=1
fi

if [[ $status -eq 0 ]]; then
    n=$(printf '%s\n' "$actual" | grep -c . || true)
    echo "Feature shard coverage OK: $n entries, each in exactly one shard."
fi

exit $status
