# shellcheck shell=bash
# Runs the setup commands from the READMEs, as written, in a fresh project, so the
# instructions can't drift from the files. A block is marked by the line
# "<!-- test: NAME -->" right before its ```bash fence.

# readme_block <file> <name>: prints the marked block's commands.
readme_block() {
    awk -v marker="<!-- test: $2 -->" '
        $0 == marker { found = 1; next }
        found && /^```bash$/ { inside = 1; next }
        inside && /^```$/ { exit }
        inside { print }
    ' "$1"
}

# run_block <file> <name>: runs the block in the current directory with KIT set.
run_block() {
    local block
    block=$(readme_block "$1" "$2")
    [[ -n "$block" ]] || fail "no block '$2' in $1"
    KIT="$REPO_ROOT" bash -euo pipefail -c "$block"
}

test_generic_setup_block_works_as_written() {
    init_repo
    run_block "$REPO_ROOT/README.md" generic-setup >/dev/null
    for f in .githooks/commit-msg .gitmessage scripts/setup-githooks.sh .github/workflows/pr-title.yml; do
        git ls-files --error-unmatch "$f" >/dev/null || fail "$f not committed"
    done
    [[ -x .githooks/commit-msg ]] || fail "hook not executable"
    assert_eq "$(git config core.hooksPath)" ".githooks"
    assert_eq "$(git config commit.template)" "$(pwd -P)/.gitmessage"
    # The hooks are live: a message out of format is refused.
    if git commit -q --allow-empty -m "wip" 2>/dev/null; then fail "bad message accepted"; fi
}

test_laravel_setup_block_works_as_written() {
    init_repo
    run_block "$REPO_ROOT/laravel/README.md" laravel-setup >/dev/null
    for f in .githooks/pre-commit .githooks/pre-push .githooks/commit-msg .githooks/phpstan-paths.sh \
        .gitmessage scripts/setup-githooks.sh scripts/check-unit-integration-group.sh \
        scripts/check-feature-suite-split.sh .github/workflows/ci.yml .github/workflows/nightly.yml \
        .github/workflows/pr-title.yml; do
        [[ -f "$f" ]] || fail "$f not copied"
    done
    [[ -x .githooks/pre-push ]] || fail "pre-push not executable"
    assert_eq "$(git config core.hooksPath)" ".githooks"
    # Every file the Laravel README's table says to copy was copied.
    while IFS= read -r dest; do
        [[ -e "$dest" ]] || fail "table entry $dest missing after setup"
    done < <(sed -n 's/^| `[^`]*\/\([^`/]*\)` | `\.githooks\/[^`]*` |.*/.githooks\/\1/p; s/^| `[^`]*\/\([^`/]*\)` | `scripts\/` |.*/scripts\/\1/p; s/^| `workflows\/\([^`]*\)` | `\.github\/workflows\/` |.*/.github\/workflows\/\1/p' "$REPO_ROOT/laravel/README.md")
}

test_readme_anchor_links_resolve() {
    # Links between the READMEs point at headings that exist.
    for anchor in 1-get-the-kit 3-each-developer-once-per-clone; do
        grep -q "(../README.md#$anchor)" "$REPO_ROOT/laravel/README.md" || fail "laravel/README.md no longer links #$anchor"
        heading=$(grep -E '^#+ ' "$REPO_ROOT/README.md" | sed -E 's/^#+ //' |
            tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9 -]//g; s/ /-/g' | grep -x "$anchor" || true)
        [[ -n "$heading" ]] || fail "no heading for #$anchor in README.md"
    done
}
