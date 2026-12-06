# AGENTS.md

Standing instructions for agents working in this repository.

## What this repo is

The account's public `.github` repository. GitHub uses its community health files as
defaults for the account's other public repositories, other repositories call its reusable
workflows, and projects copy its kits. Everything here must make sense for any project and
any reader.

## Layout

- `.github/pull_request_template.md`, `.github/ISSUE_TEMPLATE/`, `CONTRIBUTING.md`,
  `SECURITY.md`: default community health files. Keep them stack-neutral.
- `.github/workflows/`: reusable workflows (`on: workflow_call`) and `checks.yml`, this
  repo's own CI. GitHub only runs reusable workflows from this folder.
- `laravel/`: Laravel kit (hooks, guard scripts, caller workflows). Copied into projects,
  never run here.
- `templates/`: stack-neutral files to copy into projects: commit message template,
  `commit-msg` hook, hook installer, PR-title caller workflow, Dependabot config.
- `docs/ci-practices.md`: the reasoning behind all of it. `laravel/README.md` holds the
  Laravel-specific part.
- `tests/`: plain-bash tests for the hooks, scripts and workflow run steps;
  `bash tests/run.sh` (the workflow tests read YAML with `ruby`).

## Rules

- **Nothing specific to one employer, client, product or server**: no company or product
  names, ticket IDs, hostnames, tenant names, personal usernames or email addresses.
  Project values are workflow inputs, secrets or clearly marked defaults.
- **Reusable workflows are a public API.** Renaming or removing an input or secret, or
  adding a required one, breaks callers pinned to the current major tag: it needs a new
  major tag. Document every input and secret in the workflow file.
- **Hooks and scripts run on bash 3.2** (macOS's `/bin/bash`): no `mapfile`, no associative
  arrays, and guard empty arrays with `${a[@]+"${a[@]}"}` under `set -u`.
- **A change in behaviour comes with a test** in `tests/` that fails without it. Run
  `bash tests/run.sh` (and `/bin/bash tests/run.sh` on macOS) before committing.
- **Pass expressions to `run:` scripts through `env:`**, never by `${{ }}` inside the script.
- The types in `templates/gitmessage` and `TYPES` in `templates/githooks/commit-msg` must
  match; a test checks it, as it does the template's examples against the hook.
- When an action version changes in `.github/workflows/`, change the same pin in
  `laravel/workflows/`.
- Setup blocks in the READMEs marked `<!-- test: NAME -->` are run as written by
  `tests/test-readme.sh`. Change a copy step in the README and the test together.
- Scripts and hooks are committed executable.
