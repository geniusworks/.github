# shellcheck shell=bash
# Helpers shared by the test files. Sourced, not run.

fail() {
    echo "assertion failed: $*" >&2
    return 1
}

# assert_contains <haystack> <needle>
assert_contains() {
    [[ "$1" == *"$2"* ]] || fail "expected output to contain '$2'; got:"$'\n'"$1"
}

# assert_not_contains <haystack> <needle>
assert_not_contains() {
    [[ "$1" != *"$2"* ]] || fail "expected output not to contain '$2'; got:"$'\n'"$1"
}

# assert_eq <actual> <expected>
assert_eq() {
    [[ "$1" == "$2" ]] || fail "expected '$2'; got '$1'"
}

# write <path> <content>: creates parent directories.
write() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$2" >"$1"
}

# A git repository in the current directory with one commit.
init_repo() {
    git init -q -b main .
    git commit -q --allow-empty -m init
}

# A fake Laravel project for the hooks: composer.json, vendor/, and stub tools in
# vendor/bin that record their arguments in .calls/<tool>.
fake_php_project() {
    write composer.json '{}'
    write .gitignore '.calls/'
    mkdir -p vendor/bin .calls
    # PHPStan stub: fails when any named file contains PHPSTAN_ERROR.
    write vendor/bin/phpstan '#!/usr/bin/env bash
shift # "analyse"
printf "%s\n" "$*" >> .calls/phpstan
for a in "$@"; do
    [[ -f "$a" ]] && grep -q PHPSTAN_ERROR "$a" && { echo "error in $a"; exit 1; }
done
exit 0'
    chmod +x vendor/bin/phpstan
    echo 'vendor/' >>.gitignore
}

# Pint stub: "--test" fails when a file contains BAD_STYLE; a fix rewrites it to GOOD_STYLE.
fake_pint() {
    write vendor/bin/pint '#!/usr/bin/env bash
printf "%s\n" "$*" >> .calls/pint
if [[ "$1" == "--test" ]]; then
    shift; [[ "${1:-}" == "-v" ]] && shift
    ! grep -l BAD_STYLE "$@"
else
    for f in "$@"; do sed -i.bak "s/BAD_STYLE/GOOD_STYLE/" "$f" && rm -f "$f.bak"; done
fi'
    chmod +x vendor/bin/pint
}
