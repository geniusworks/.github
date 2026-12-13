# shellcheck shell=bash
# Tests for the reusable audit workflows and the Dependabot template: the inputs every
# audit workflow shares, and the run script of pip-audit.yml, extracted from the workflow
# and run against a stub pip-audit.

WORKFLOWS="$REPO_ROOT/.github/workflows"

# audit_step: runs the "Audit requirements" step of pip-audit.yml with $REQUIREMENTS;
# output in $out, status returned. The stub pip-audit fails for any file named bad*.
audit_step() {
    ruby -ryaml -e '
        step = YAML.load_file(ARGV[0])["jobs"]["pip-audit"]["steps"].find { |s| s["name"] == "Audit requirements" }
        print step["run"]' "$WORKFLOWS/pip-audit.yml" >step.sh
    write bin/pip-audit '#!/usr/bin/env bash
echo "audited $2"
[[ "$2" != bad* ]]'
    chmod +x bin/pip-audit
    out=$(PATH="$PWD/bin:$PATH" bash -eo pipefail step.sh 2>&1)
}

test_pip_audit_checks_every_file() {
    REQUIREMENTS='requirements.txt requirements-dev.txt' audit_step || fail "failed:"$'\n'"$out"
    assert_contains "$out" "audited requirements.txt"
    assert_contains "$out" "audited requirements-dev.txt"
}

test_pip_audit_fails_if_any_file_fails_but_still_checks_the_rest() {
    if REQUIREMENTS='bad.txt requirements.txt' audit_step; then fail "passed with a failing file"; fi
    assert_contains "$out" "audited requirements.txt"
}

test_pip_audit_rejects_an_empty_list() {
    if REQUIREMENTS='' audit_step; then fail "passed with no files"; fi
    assert_contains "$out" "::error::No requirements files given."
}

test_audit_workflows_run_in_the_working_directory_input() {
    for workflow in npm-audit php-dependency-audit pip-audit; do
        result=$(ruby -ryaml -e '
            w = YAML.load_file(ARGV[0])
            input = w[true]["workflow_call"]["inputs"]["working-directory"]
            job = w["jobs"].values.first
            puts [input && input["default"], job.dig("defaults", "run", "working-directory")].inspect
            ' "$WORKFLOWS/$workflow.yml")
        assert_eq "$result" '[".", "${{ inputs.working-directory }}"]' || fail "$workflow.yml"
    done
}

test_npm_audit_caches_from_the_working_directory() {
    result=$(ruby -ryaml -e '
        step = YAML.load_file(ARGV[0])["jobs"]["npm-audit"]["steps"].find { |s| s["name"] == "Setup Node.js" }
        print step["with"]["cache-dependency-path"]' "$WORKFLOWS/npm-audit.yml")
    assert_eq "$result" '${{ inputs.working-directory }}/package-lock.json'
}

test_dependabot_template_is_security_only_on_the_default_branch() {
    result=$(ruby -ryaml -e '
        updates = YAML.load_file(ARGV[0])["updates"]
        puts updates.map { |u| u["package-ecosystem"] }.sort.join(" ")
        puts updates.count { |u| u.key?("target-branch") }
        puts updates.map { |u| u["open-pull-requests-limit"] }.uniq.inspect
        ' "$REPO_ROOT/templates/dependabot.yml")
    assert_eq "$result" "composer github-actions npm nuget pip"$'\n'"0"$'\n'"[0]"
}
