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
| [`pip-audit.yml`](.github/workflows/pip-audit.yml) | `pip-audit` on one or more requirements files |
| [`nuget-audit.yml`](.github/workflows/nuget-audit.yml) | `dotnet list package --vulnerable` on a .NET solution or project, transitive packages included, at a chosen severity |
| [`laravel-tests.yml`](.github/workflows/laravel-tests.yml) | `php artisan test` against a PostgreSQL service, optionally parallel and sharded |
| [`laravel-deploy.yml`](.github/workflows/laravel-deploy.yml) | SSH deploy that always ends out of maintenance mode and reloads php-fpm |
| [`pr-title.yml`](.github/workflows/pr-title.yml) | checks a pull request title with the project's own `commit-msg` hook |

Each file lists its inputs and secrets at the top. The four audit workflows take a
`working-directory` input for a project whose manifest isn't in the repository root. The callers in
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

## Using this in a project

### 1. Get the kit

Clone this repository once, anywhere, and point `KIT` at it. Every command below runs from
the root of the project you're setting up.

```bash
gh repo clone geniusworks/.github ~/src/dotgithub    # or: git clone https://github.com/geniusworks/.github.git ~/src/dotgithub
KIT=~/src/dotgithub
```

### 2. Copy in the commit message convention

For any project, whatever its stack:

<!-- test: generic-setup -->
```bash
mkdir -p .githooks scripts .github/workflows
cp "$KIT"/templates/githooks/commit-msg .githooks/
cp "$KIT"/templates/gitmessage .gitmessage
cp "$KIT"/templates/scripts/setup-githooks.sh scripts/
cp "$KIT"/templates/workflows/pr-title.yml .github/workflows/
./scripts/setup-githooks.sh
git add .githooks .gitmessage scripts .github/workflows/pr-title.yml
git commit -m "build: add commit message template and checks"
```

For a Laravel project, follow [laravel/README.md](laravel/README.md) instead; it includes
these files.

For security-only Dependabot, also copy the template and keep the ecosystems the project
uses, with one entry per folder that holds a manifest:

```bash
cp "$KIT"/templates/dependabot.yml .github/dependabot.yml
```

### 3. Each developer, once per clone

```bash
./scripts/setup-githooks.sh
```

Git doesn't enable hooks from a fresh clone on its own. This points `core.hooksPath` at
`.githooks/` and `commit.template` at `.gitmessage`. Add the line to the project's README.

### 4. Repository settings on GitHub

In the project's **Settings**:

- **Rules → Rulesets** (or **Branches**): protect the default branch and require the CI
  checks. A job that calls a reusable workflow reports as `<calling job> / <called job>`,
  e.g. `title / title` for the PR-title check. The checks appear in the list after they
  have run once.
- **General → Pull Requests**: if you squash-merge, set the squash commit message to
  default to the pull request title. The PR-title check keeps that title in the commit
  format.
- **Advanced Security**: turn on Dependabot alerts and security updates (the Dependabot
  template only routes them), and private vulnerability reporting (`SECURITY.md` asks
  reporters to use it).
- **Secrets and variables → Actions**: the secrets the deploy workflows name in their
  header comments.

### Opting out of a default

A project's own file replaces the default from this repository. To drop one, add the file
to the project: an empty `.github/pull_request_template.md` removes the PR template; a
project's own `.github/ISSUE_TEMPLATE/` replaces all the issue forms.

### Keeping a project current

Workflows called with `@v1` pick up changes when the `v1` tag moves; nothing to do in the
project. Copied files don't change by themselves. Pull the kit and compare:

```bash
git -C "$KIT" pull
diff -r "$KIT"/templates/githooks .githooks     # and likewise for scripts/ and .gitmessage
```

## Background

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
bash tests/run.sh          # hooks, scripts, PR-title step and README setup commands (needs ruby)
```

CI ([`checks.yml`](.github/workflows/checks.yml)) also runs actionlint on every workflow,
ShellCheck on every script, and the tests on macOS under `/bin/bash` 3.2, so the hooks keep
working with the bash macOS ships.

## License

[MIT](LICENSE)
