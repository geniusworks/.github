# shellcheck shell=bash
# Tests for templates/githooks/commit-msg and templates/gitmessage.

HOOK="$REPO_ROOT/templates/githooks/commit-msg"

# check <message>: runs the hook on the message; output in $out, status returned.
check() {
    [[ -d .git ]] || git init -q -b main .
    printf '%s\n' "$1" >msg
    out=$(bash "$HOOK" msg 2>&1)
}

accepts() { check "$1" || fail "rejected: $1"$'\n'"$out"; }
rejects() { if check "$1"; then fail "accepted: $1"; fi; }

test_accepts_valid_subjects() {
    accepts 'feat: add export to CSV'
    accepts 'fix(auth): reject expired reset tokens'
    accepts 'feat!: drop support for PHP 8.2'
    accepts 'refactor(api/v2)!: rename the user resource'
    accepts 'chore(deps): bump guzzle to 7.9'
    accepts 'ci(github-actions): cache composer'
}

test_rejects_missing_or_unknown_type() {
    rejects 'add export to CSV'
    assert_contains "$out" 'type(scope): description'
    rejects 'feature: add export'
    rejects 'Fix: capitalised type'
    rejects 'fix(Auth): capitalised scope'
}

test_rejects_bad_punctuation() {
    rejects 'fix:no space after colon'
    rejects 'fix:  two spaces'
    assert_contains "$out" 'one space after the colon'
    rejects 'fix: '
    assert_contains "$out" 'no description'
    rejects 'fix: trailing full stop.'
    assert_contains "$out" 'full stop'
}

test_subject_length_warns_then_fails() {
    accepts 'feat: a subject that runs a little past fifty chars'
    assert_contains "$out" 'aim for 50'
    rejects "feat: $(printf 'x%.0s' {1..70})"
    assert_contains "$out" 'the limit is 72'
}

test_requires_blank_line_after_subject() {
    rejects $'fix: handle empty input\nNo blank line before this body.'
    assert_contains "$out" 'blank line between the subject and the body'
    accepts $'fix: handle empty input\n\nThe parser assumed at least one row.\n\nCloses #12'
}

test_long_body_lines_warn_except_urls_and_code() {
    long="$(printf 'word %.0s' {1..20})"
    accepts $'fix: wrap body\n\n'"$long"
    assert_contains "$out" '1 body line(s) over 72'
    accepts $'fix: link\n\nSee https://example.com/'"$(printf 'a%.0s' {1..80})"$'\n\n    '"$long"
    assert_not_contains "$out" 'body line'
}

test_ignores_comments_scissors_and_surrounding_blank_lines() {
    accepts $'\n\nfeat: add search\n# a comment line\n\nBody.\n\n# ------------------------ >8 ------------------------\nnot a valid line at all.'
    # The first non-comment line is the subject, even below a valid-looking comment.
    rejects $'# feat: looks valid\nnot a valid subject'
    rejects $'feat: add search\nbody text\n# ------------------------ >8 ------------------------'
}

test_respects_core_comment_char() {
    git init -q -b main .
    git config core.commentChar ';'
    accepts $'; comment\nfix: semicolon comments'
    # With ";" as the comment character, "#" lines are part of the message.
    rejects $'# not a comment now\nfix: semicolon comments'
}

test_skips_git_generated_and_autosquash_messages() {
    accepts "Merge branch 'feature' into main"
    accepts 'Revert "feat: add search"'
    accepts 'fixup! feat: add search'
    accepts 'squash! feat: add search'
    accepts 'amend! feat: add search'
}

test_empty_message_left_to_git() {
    accepts $'# only comments\n'
}

test_skip_hooks_bypasses() {
    printf 'not conventional\n' >msg
    SKIP_HOOKS=1 bash "$HOOK" msg
}

test_rejected_commit_through_git() {
    init_repo
    mkdir .githooks && cp "$HOOK" .githooks/ && git config core.hooksPath .githooks
    if out=$(git commit --allow-empty -m 'did some stuff' 2>&1); then fail "commit should be rejected"; fi
    assert_contains "$out" 'type(scope): description'
    git commit -q --allow-empty -m 'chore: empty commit'
    assert_eq "$(git log -1 --format=%s)" 'chore: empty commit'
}

test_unedited_template_aborts_commit() {
    init_repo
    mkdir .githooks && cp "$HOOK" .githooks/ && git config core.hooksPath .githooks
    cp "$REPO_ROOT/templates/gitmessage" .gitmessage
    git config commit.template "$(pwd)/.gitmessage"
    if GIT_EDITOR=true git commit --allow-empty 2>/dev/null; then fail "commit should abort"; fi
}

test_template_examples_pass_the_hook() {
    # Subject examples in the template, indented under "Subject".
    examples=$(sed -n 's/^#   \([a-z]*[(!:].*\)$/\1/p' "$REPO_ROOT/templates/gitmessage")
    [[ -n "$examples" ]] || fail "no examples found in the template"
    while IFS= read -r e; do accepts "$e"; done <<<"$examples"
}

test_template_types_match_hook_types() {
    template_types=$(sed -n 's/^#   \([a-z]*\)  .*/\1/p' "$REPO_ROOT/templates/gitmessage" | sort | tr '\n' ' ')
    hook_types=$(sed -n 's/^TYPES="\(.*\)"/\1/p' "$HOOK" | tr ' ' '\n' | sort | tr '\n' ' ')
    assert_eq "$template_types" "$hook_types"
}
