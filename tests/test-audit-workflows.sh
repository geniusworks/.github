# shellcheck shell=bash
# Tests for the reusable audit workflows and the Dependabot template: the inputs every
# audit workflow shares, and the run scripts of pip-audit.yml and nuget-audit.yml, extracted
# from the workflow and run against a stub pip-audit or dotnet.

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
    for workflow in npm-audit nuget-audit php-dependency-audit pip-audit; do
        result=$(ruby -ryaml -e '
            w = YAML.load_file(ARGV[0])
            input = w[true]["workflow_call"]["inputs"]["working-directory"]
            job = w["jobs"].values.first
            puts [input && input["default"], job.dig("defaults", "run", "working-directory")].inspect
            ' "$WORKFLOWS/$workflow.yml")
        assert_eq "$result" '[".", "${{ inputs.working-directory }}"]' || fail "$workflow.yml"
    done
}

# nuget_step <step name>: runs that step of nuget-audit.yml with $AUDIT_LEVEL and $PROJECT;
# output in $out, status returned. The stub dotnet records its arguments in calls.txt, prints
# $REPORT and exits with $DOTNET_STATUS (default 0).
nuget_step() {
    ruby -ryaml -e '
        step = YAML.load_file(ARGV[0])["jobs"]["nuget-audit"]["steps"].find { |s| s["name"] == ARGV[1] }
        print step["run"]' "$WORKFLOWS/nuget-audit.yml" "$1" >step.sh
    write bin/dotnet '#!/usr/bin/env bash
printf "%s\n" "$*" >>calls.txt
printf "%s" "${REPORT:-}"
exit "${DOTNET_STATUS:-0}"'
    chmod +x bin/dotnet
    out=$(PATH="$PWD/bin:$PATH" bash -eo pipefail step.sh 2>&1)
}

# nuget_report <top-level package JSON> [<transitive package JSON>]: the report
# `dotnet list package --vulnerable --include-transitive --format json` prints, for one
# project under the current directory, in the shape .NET 10 writes it.
nuget_report() {
    printf '{"version": 1, "parameters": "--vulnerable --include-transitive",
  "sources": ["https://api.nuget.org/v3/index.json"],
  "projects": [
    {"path": "%s/src/App/App.csproj",
     "frameworks": [{"framework": "net10.0", "topLevelPackages": [%s], "transitivePackages": [%s]}]},
    {"path": "%s/src/Clean/Clean.csproj"}]}' "$PWD" "$1" "${2:-}" "$PWD"
}

HIGH_PACKAGE='{"id": "Example.Json", "requestedVersion": "12.0.1", "resolvedVersion": "12.0.1",
  "vulnerabilities": [{"severity": "High", "advisoryurl": "https://github.com/advisories/GHSA-high"}]}'
LOW_PACKAGE='{"id": "Example.Http", "resolvedVersion": "4.3.0",
  "vulnerabilities": [{"severity": "Low", "advisoryurl": "https://github.com/advisories/GHSA-low"}]}'

test_nuget_audit_fails_at_the_audit_level_and_names_the_package() {
    if AUDIT_LEVEL=high PROJECT='' REPORT=$(nuget_report "$HIGH_PACKAGE") nuget_step 'Audit packages'; then
        fail "passed with a high vulnerability at audit-level high:"$'\n'"$out"
    fi
    assert_contains "$out" "::error::High: Example.Json 12.0.1 in src/App/App.csproj, https://github.com/advisories/GHSA-high"
}

test_nuget_audit_reports_but_passes_below_the_audit_level() {
    AUDIT_LEVEL=moderate PROJECT='' REPORT=$(nuget_report "$LOW_PACKAGE") nuget_step 'Audit packages' ||
        fail "failed on a low vulnerability at audit-level moderate:"$'\n'"$out"
    assert_contains "$out" "Low, below moderate: Example.Http 4.3.0 in src/App/App.csproj"
    assert_not_contains "$out" "::error::"
}

test_nuget_audit_checks_transitive_packages() {
    if AUDIT_LEVEL=moderate PROJECT='' REPORT=$(nuget_report "" "$HIGH_PACKAGE") nuget_step 'Audit packages'; then
        fail "passed with a high transitive vulnerability"
    fi
    assert_contains "$out" "::error::High: Example.Json 12.0.1"
    assert_contains "$(cat calls.txt)" "--include-transitive"
}

test_nuget_audit_passes_with_no_vulnerabilities() {
    AUDIT_LEVEL=low PROJECT='' REPORT=$(nuget_report "") nuget_step 'Audit packages' || fail "failed:"$'\n'"$out"
    assert_contains "$out" "No known vulnerabilities."
}

test_nuget_audit_fails_when_dotnet_fails() {
    if AUDIT_LEVEL=moderate PROJECT=Missing.sln DOTNET_STATUS=1 nuget_step 'Audit packages'; then
        fail "passed when dotnet list failed"
    fi
}

test_nuget_audit_rejects_an_unknown_audit_level() {
    if AUDIT_LEVEL=severe PROJECT='' REPORT=$(nuget_report "") nuget_step 'Audit packages'; then
        fail "passed with audit-level severe"
    fi
    assert_contains "$out" "::error::audit-level must be low, moderate, high or critical, not 'severe'."
}

test_nuget_audit_passes_the_project_input_to_dotnet_only_when_given() {
    AUDIT_LEVEL=low PROJECT='App.slnx' REPORT=$(nuget_report "") nuget_step 'Audit packages' || fail "$out"
    AUDIT_LEVEL=low PROJECT='' REPORT=$(nuget_report "") nuget_step 'Audit packages' || fail "$out"
    PROJECT='App.slnx' nuget_step 'Restore packages' || fail "$out"
    PROJECT='' nuget_step 'Restore packages' || fail "$out"
    assert_eq "$(cat calls.txt)" "list App.slnx package --vulnerable --include-transitive --format json
list package --vulnerable --include-transitive --format json
restore App.slnx -p:NuGetAudit=false
restore -p:NuGetAudit=false"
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
