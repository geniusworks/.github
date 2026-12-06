# .github

Defaults for every public repository on this account, reusable GitHub Actions workflows,
and a kit of CI workflows, git hooks and guard scripts for Laravel projects.

## What GitHub uses automatically

GitHub reads the community health files in a public repository named `.github` and uses
them in each of the owner's public repositories that has no file of its own with that name.

| File | Used as |
|---|---|
| [`.github/pull_request_template.md`](.github/pull_request_template.md) | pull request description |
| [`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/) | bug report and feature request forms |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | contribution guidelines |
| [`SECURITY.md`](SECURITY.md) | security policy |

A repository's own file replaces the default entirely; the two are not merged. For a
repository with its own `.github/ISSUE_TEMPLATE/` folder, none of these issue templates
apply.

`SECURITY.md` asks for reports through GitHub's private vulnerability reporting, which is
turned on in each repository's security settings.

## Reusable workflows

Call them from a job with `uses:`, pinned to a release tag:

```yaml
jobs:
  audit:
    uses: geniusworks/.github/.github/workflows/php-dependency-audit.yml@v1
```

| Workflow | What it does |
|---|---|
| [`php-ci.yml`](.github/workflows/php-ci.yml) | PHPStan and a Pint or PHP-CS-Fixer check; on pull requests, only the changed files |
| [`php-dependency-audit.yml`](.github/workflows/php-dependency-audit.yml) | `composer audit` on composer.lock |
| [`npm-audit.yml`](.github/workflows/npm-audit.yml) | `npm audit` at a chosen severity |
| [`laravel-tests.yml`](.github/workflows/laravel-tests.yml) | `php artisan test` against a PostgreSQL service, optionally parallel and sharded |
| [`laravel-deploy.yml`](.github/workflows/laravel-deploy.yml) | SSH deploy that always ends out of maintenance mode and reloads php-fpm |
| [`pr-title.yml`](.github/workflows/pr-title.yml) | checks a pull request title with the project's own `commit-msg` hook |

Each file lists its inputs and secrets at the top. The callers in
[`laravel/workflows/`](laravel/workflows/) and [`templates/workflows/`](templates/workflows/)
show them in use.

## Kits to copy

- [`templates/`](templates/), for any project:
  - [`gitmessage`](templates/gitmessage): commit message template for Conventional Commits.
  - [`githooks/commit-msg`](templates/githooks/commit-msg): hook that checks commit messages
    against that format.
  - [`scripts/setup-githooks.sh`](templates/scripts/setup-githooks.sh): enables the
    project's `.githooks/` and `.gitmessage` in a clone.
  - [`workflows/pr-title.yml`](templates/workflows/pr-title.yml): runs the `commit-msg` hook
    on pull request titles, which become the commit subject in a squash merge.
  - [`dependabot.yml`](templates/dependabot.yml): Dependabot for security updates only.
- [`laravel/`](laravel/README.md): CI, nightly and deploy callers, pre-commit and pre-push
  hooks, and the scripts that keep tests in the right CI tier.

For any project, enable the commit message convention with:

```bash
mkdir -p .githooks scripts
cp templates/githooks/commit-msg .githooks/
cp templates/gitmessage .gitmessage
cp templates/scripts/setup-githooks.sh scripts/
cp templates/workflows/pr-title.yml .github/workflows/    # if you squash-merge
./scripts/setup-githooks.sh    # each developer runs this once per clone
```

[docs/ci-practices.md](docs/ci-practices.md) explains the choices behind them: three tiers
of CI, Conventional Commits, pre-push checks on the push range, auto-fixing pre-commit
hooks, security-only Dependabot, and deploys that restore service.

## Releases

Callers pin a major tag such as `v1`. After a compatible change is merged, move the tag:

```bash
git tag -f v1 && git push -f origin v1
```

A change that breaks callers (a renamed or removed input, a new required input or secret)
gets the next major tag instead.

## Development

```bash
bash tests/run.sh          # hook, template, guard-script and PR-title tests (needs ruby)
```

CI ([`checks.yml`](.github/workflows/checks.yml)) also runs actionlint on every workflow,
ShellCheck on every script, and the tests on macOS under `/bin/bash` 3.2, so the hooks keep
working with the bash macOS ships.

## License

[MIT](LICENSE)
