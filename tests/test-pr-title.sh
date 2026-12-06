# shellcheck shell=bash
# Tests for the run script of .github/workflows/pr-title.yml, extracted from the
# workflow and run against the real commit-msg hook.

WORKFLOW="$REPO_ROOT/.github/workflows/pr-title.yml"

# check_title <title>: runs the "Check title" step; output in $out, status returned.
check_title() {
    [[ -d .git ]] || git init -q -b main .
    ruby -ryaml -e '
        step = YAML.load_file(ARGV[0])["jobs"]["title"]["steps"].find { |s| s["name"] == "Check title" }
        print step["run"]' "$WORKFLOW" >step.sh
    mkdir -p runner-temp
    out=$(TITLE="$1" HOOK="${HOOK:-.githooks/commit-msg}" RUNNER_TEMP=runner-temp \
        bash -eo pipefail step.sh 2>&1)
}

with_hook() {
    mkdir -p .githooks
    cp "$REPO_ROOT/templates/githooks/commit-msg" .githooks/
}

test_title_in_format_passes() {
    with_hook
    check_title 'feat(search): add filters' || fail "rejected:"$'\n'"$out"
}

test_title_out_of_format_fails() {
    with_hook
    if check_title 'Add filters to search'; then fail "accepted a bad title"; fi
    assert_contains "$out" "::error::The pull request title doesn't follow"
}

test_title_starting_with_dash_or_containing_quotes_is_passed_as_data() {
    with_hook
    check_title 'fix: handle "--force" and $(whoami) in names' || fail "rejected:"$'\n'"$out"
    assert_contains "$out" 'Title: fix: handle "--force" and $(whoami) in names'
}

test_missing_hook_is_an_error() {
    if check_title 'feat: anything'; then fail "passed without a hook"; fi
    assert_contains "$out" "No commit-msg hook at .githooks/commit-msg"
}

test_custom_hook_path() {
    mkdir -p tools
    cp "$REPO_ROOT/templates/githooks/commit-msg" tools/check-msg
    HOOK=tools/check-msg check_title 'docs: explain setup' || fail "rejected:"$'\n'"$out"
}

test_project_types_apply() {
    with_hook
    sed -i.bak 's/^TYPES=".*"/TYPES="feat fix security"/' .githooks/commit-msg
    check_title 'security: rotate signing keys' || fail "rejected:"$'\n'"$out"
    if check_title 'chore: tidy'; then fail "accepted a type the project removed"; fi
}
