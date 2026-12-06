# shellcheck shell=bash
# Sourced by pre-commit and pre-push: which PHP files PHPStan should be given.
# Passing PHPStan a file outside its configured paths makes it analyse something a
# full run never does, so both hooks filter through is_analysed_path.

# Paths PHPStan analyses (match the `paths` in phpstan.neon) and paths to leave out
# (match its `excludePaths`, e.g. fixtures that break rules on purpose). Shell globs,
# space-separated; `*` also matches `/`. Override with PHPSTAN_PATHS / PHPSTAN_EXCLUDE
# (PHPSTAN_EXCLUDE= with an empty value excludes nothing).
set -f # split the patterns without expanding them against the working tree
# shellcheck disable=SC2206
ANALYSED_PATHS=(${PHPSTAN_PATHS:-app/*.php tests/*.php})
# shellcheck disable=SC2206
EXCLUDED_PATHS=(${PHPSTAN_EXCLUDE-tests/*/Fixtures/*})
set +f

# is_analysed_path <file>: true when the file exists, matches ANALYSED_PATHS and
# matches none of EXCLUDED_PATHS.
is_analysed_path() {
    local p
    [[ -f "$1" ]] || return 1
    for p in ${EXCLUDED_PATHS[@]+"${EXCLUDED_PATHS[@]}"}; do
        # shellcheck disable=SC2053 # glob match intended
        [[ "$1" == $p ]] && return 1
    done
    for p in "${ANALYSED_PATHS[@]}"; do
        # shellcheck disable=SC2053
        [[ "$1" == $p ]] && return 0
    done
    return 1
}
