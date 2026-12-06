# shellcheck shell=bash
# Tests for laravel/githooks/pre-commit, laravel/githooks/pre-push and
# templates/scripts/setup-githooks.sh, run through real git commits and pushes.

HOOKS="$REPO_ROOT/laravel/githooks"
SETUP="$REPO_ROOT/templates/scripts/setup-githooks.sh"

# A project with the hooks installed and a bare remote holding main.
project_with_remote() {
    git init -q --bare remote.git
    mkdir work && cd work || return
    init_repo
    fake_php_project
    git add -A && SKIP_HOOKS=1 git commit -q -m project
    git remote add origin ../remote.git
    git push -q origin main
    git config core.hooksPath "$HOOKS"
}

phpstan_calls() { cat .calls/phpstan 2>/dev/null || true; }

# ---------- pre-push ----------

test_push_analyses_only_changed_analysed_files() {
    project_with_remote
    write app/Changed.php '<?php'
    write app/Models/Nested.php '<?php'
    write tests/Unit/Fixtures/Broken.php '<?php PHPSTAN_ERROR'
    write README.md 'docs'
    write config/app.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m change
    git push -q origin main 2>&1
    calls=$(phpstan_calls)
    assert_contains "$calls" "app/Changed.php"
    assert_contains "$calls" "app/Models/Nested.php"
    assert_not_contains "$calls" "Fixtures"
    assert_not_contains "$calls" "README.md"
    assert_not_contains "$calls" "config/app.php"
}

test_push_skips_phpstan_when_nothing_analysed_changed() {
    project_with_remote
    write README.md 'docs'
    git add -A && SKIP_HOOKS=1 git commit -q -m docs
    out=$(git push origin main 2>&1)
    assert_contains "$out" "No analysed PHP files in this push"
    assert_eq "$(phpstan_calls)" ""
}

test_push_of_new_branch_checks_commits_the_remote_lacks() {
    project_with_remote
    write app/OnMain.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m main-change && git push -q origin main
    : >.calls/phpstan
    git checkout -q -b feature
    write app/OnFeature.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m feature-change
    git push -q origin feature 2>&1
    calls=$(phpstan_calls)
    assert_contains "$calls" "app/OnFeature.php"
    assert_not_contains "$calls" "app/OnMain.php"
}

test_push_ignores_files_deleted_in_the_range() {
    project_with_remote
    write app/Doomed.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m add && git push -q origin main
    : >.calls/phpstan
    git rm -q app/Doomed.php && write app/Kept.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m delete
    git push -q origin main 2>&1
    calls=$(phpstan_calls)
    assert_contains "$calls" "app/Kept.php"
    assert_not_contains "$calls" "Doomed"
}

test_push_fails_when_phpstan_fails() {
    project_with_remote
    write app/Bad.php '<?php PHPSTAN_ERROR'
    git add -A && SKIP_HOOKS=1 git commit -q -m bad
    if out=$(git push origin main 2>&1); then fail "push should have been rejected"; fi
    assert_contains "$out" "PHPStan failed"
}

test_push_branch_deletion_runs_nothing() {
    project_with_remote
    git push -q origin main:doomed
    : >.calls/phpstan
    git push -q origin :doomed 2>&1
    assert_eq "$(phpstan_calls)" ""
}

test_push_full_mode_passes_no_paths() {
    project_with_remote
    write README.md 'docs'
    git add -A && SKIP_HOOKS=1 git commit -q -m docs
    PHPSTAN_FULL=1 git push -q origin main 2>&1
    assert_eq "$(phpstan_calls)" "--no-progress"
}

test_push_custom_paths() {
    project_with_remote
    write src/Lib.php '<?php'
    write app/Ignored.php '<?php'
    git add -A && SKIP_HOOKS=1 git commit -q -m src
    PHPSTAN_PATHS='src/*.php' PHPSTAN_EXCLUDE='' git push -q origin main 2>&1
    calls=$(phpstan_calls)
    assert_contains "$calls" "src/Lib.php"
    assert_not_contains "$calls" "app/Ignored.php"
}

test_push_skip_hooks() {
    project_with_remote
    write app/Bad.php '<?php PHPSTAN_ERROR'
    git add -A && SKIP_HOOKS=1 git commit -q -m bad
    SKIP_HOOKS=1 git push -q origin main 2>&1
}

# ---------- pre-commit ----------

test_commit_autofixes_style_and_restages() {
    project_with_remote
    fake_pint
    write app/Style.php '<?php BAD_STYLE'
    git add app/Style.php
    git commit -q -m style 2>&1
    assert_eq "$(git show HEAD:app/Style.php)" '<?php GOOD_STYLE'
    git diff --quiet || fail "working tree should be clean"
}

test_commit_refuses_to_restage_partially_staged_file() {
    project_with_remote
    fake_pint
    write app/Partial.php '<?php BAD_STYLE'
    git add app/Partial.php
    printf '%s\n' '// unstaged edit' >>app/Partial.php
    if out=$(git commit -m partial 2>&1); then fail "commit should have been rejected"; fi
    assert_contains "$out" "also have unstaged changes"
    assert_contains "$(cat app/Partial.php)" "BAD_STYLE"
    assert_not_contains "$(git show :app/Partial.php)" "unstaged edit"
}

test_commit_blocked_by_phpstan() {
    project_with_remote
    write app/Bad.php '<?php PHPSTAN_ERROR'
    git add app/Bad.php
    if out=$(git commit -m bad 2>&1); then fail "commit should have been rejected"; fi
    assert_contains "$out" "PHPStan failed"
}

test_commit_gives_phpstan_only_its_configured_paths() {
    project_with_remote
    write app/Ok.php '<?php'
    write config/app.php '<?php PHPSTAN_ERROR'
    write tests/Unit/Fixtures/Broken.php '<?php PHPSTAN_ERROR'
    git add -A
    git commit -q -m paths 2>&1
    calls=$(phpstan_calls)
    assert_contains "$calls" "app/Ok.php"
    assert_not_contains "$calls" "config/app.php"
    assert_not_contains "$calls" "Fixtures"
}

test_commit_skips_blade_templates() {
    project_with_remote
    write resources/views/page.blade.php 'PHPSTAN_ERROR'
    git add -A
    out=$(git commit -m view 2>&1)
    assert_contains "$out" "No PHP files staged"
}

test_commit_removes_nul_file() {
    project_with_remote
    write NUL 'junk'
    write app/Ok.php '<?php'
    git add app/Ok.php
    git commit -q -m ok 2>&1
    [[ ! -e NUL ]] || fail "NUL should have been removed"
}

test_commit_handles_paths_with_spaces() {
    project_with_remote
    fake_pint
    write "app/With Space.php" '<?php BAD_STYLE'
    git add -A
    git commit -q -m spaces 2>&1
    assert_eq "$(git show 'HEAD:app/With Space.php')" '<?php GOOD_STYLE'
}

# ---------- setup-githooks ----------

test_setup_points_git_at_githooks() {
    init_repo
    mkdir .githooks && cp "$HOOKS"/pre-commit .githooks/
    bash "$SETUP" >/dev/null
    assert_eq "$(git config --local core.hooksPath)" ".githooks"
}

test_setup_refuses_to_replace_other_hooks_path_without_force() {
    init_repo
    mkdir .githooks
    git config --local core.hooksPath elsewhere
    if bash "$SETUP" 2>/dev/null; then fail "expected refusal"; fi
    assert_eq "$(git config --local core.hooksPath)" "elsewhere"
    bash "$SETUP" --force >/dev/null
    assert_eq "$(git config --local core.hooksPath)" ".githooks"
}

test_setup_fails_without_githooks_dir() {
    init_repo
    if bash "$SETUP" 2>/dev/null; then fail "expected failure"; fi
}

test_setup_sets_commit_template_when_project_has_one() {
    init_repo
    mkdir .githooks
    cp "$REPO_ROOT/templates/gitmessage" .gitmessage
    bash "$SETUP" >/dev/null
    assert_eq "$(git config --local commit.template)" "$(pwd -P)/.gitmessage"
}

test_setup_leaves_commit_template_alone_without_gitmessage() {
    init_repo
    mkdir .githooks
    bash "$SETUP" >/dev/null
    assert_eq "$(git config --local commit.template || true)" ""
}
