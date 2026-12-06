# Laravel kit

Git hooks, guard scripts and caller workflows for a Laravel project on PostgreSQL, built
on the reusable workflows in this repository and the stack-neutral files in
[`templates/`](../templates/). Copy what you need; nothing here applies to
a project until it is copied in.

| Here | Copy to | What it does |
|---|---|---|
| `githooks/pre-commit` | `.githooks/pre-commit` | PHPStan on staged files; style fixed with Pint or PHP-CS-Fixer and re-staged |
| `githooks/pre-push` | `.githooks/pre-push` | PHPStan on the files the push adds to the remote |
| `githooks/phpstan-paths.sh` | `.githooks/phpstan-paths.sh` | which paths both hooks give PHPStan |
| `../templates/githooks/commit-msg` | `.githooks/commit-msg` | Conventional Commits check |
| `../templates/gitmessage` | `.gitmessage` | commit message template |
| `../templates/scripts/setup-githooks.sh` | `scripts/` | sets `core.hooksPath` to `.githooks` and `commit.template` to `.gitmessage` |
| `scripts/check-unit-integration-group.sh` | `scripts/` | DB-bound Unit tests must be tagged `integration` |
| `scripts/check-feature-suite-split.sh` | `scripts/` | every `tests/Feature` entry is in exactly one shard |
| `workflows/ci.yml` | `.github/workflows/` | pull requests and pushes to main |
| `workflows/nightly.yml` | `.github/workflows/` | audits, full PHPStan, Feature shards |
| `workflows/deploy-staging.yml` | `.github/workflows/` | SSH deploy of `develop` |
| `workflows/deploy-production.yml` | `.github/workflows/` | SSH deploy of `main` |

## Setting up a project

### Prerequisites

The hooks and workflows assume the project has:

- PHPStan (or Larastan) and Pint (or PHP-CS-Fixer) in `require-dev`. Without them the hooks
  skip those checks silently; `php-ci.yml` fails if PHPStan is missing.
- A `phpstan.neon`, whose `paths` the hooks and `ci.yml` are set to match (see below).
- A `.env.example`. The test workflow copies it to `.env` and generates a key.
- `Feature-*` test suites in `phpunit.xml`, if you use the nightly shards.

### Copy the files

Get the kit as the [main README](../README.md#1-get-the-kit) describes, so `KIT` points at
your clone, then from the project's root:

<!-- test: laravel-setup -->
```bash
mkdir -p .githooks scripts .github/workflows
cp "$KIT"/laravel/githooks/* "$KIT"/templates/githooks/* .githooks/
cp "$KIT"/templates/gitmessage .gitmessage
cp "$KIT"/laravel/scripts/*.sh "$KIT"/templates/scripts/*.sh scripts/
cp "$KIT"/laravel/workflows/*.yml "$KIT"/templates/workflows/*.yml .github/workflows/
./scripts/setup-githooks.sh
```

Leave out the deploy workflows if the project doesn't deploy over SSH, and `pr-title.yml`
if you don't squash-merge.

### Adjust

- **Branches.** The callers assume `main` for production and `develop` for staging.
- **PHPStan paths.** `githooks/phpstan-paths.sh` defaults to `app/` and `tests/`, excluding
  `tests/*/Fixtures/`. Match it to `paths` and `excludePaths` in `phpstan.neon`, and match
  `include-pattern` and `exclude-pattern` in `ci.yml` to the same paths.
- **Shards.** Define `Feature-*` test suites in `phpunit.xml` that together list every
  directory and root-level test file under `tests/Feature`, and put their names in the
  `nightly.yml` matrix.
- **Database.** The callers use the PostGIS image and create `citext` and `postgis`. For
  plain PostgreSQL, drop `postgres-image` and `postgres-extensions`.
- **PHP-FPM.** Set `php-fpm-service` to the server's unit name, and give the deploy user
  passwordless sudo for `systemctl reload` of that unit only.
- **Secrets.** Add the secrets each deploy workflow lists in its header comment.

Then commit the files, and finish with steps 3 and 4 of the
[main README](../README.md#3-each-developer-once-per-clone): each developer's one-time
setup, and the repository settings.

## Hook switches

| Variable or file | Effect |
|---|---|
| `SKIP_HOOKS=1 git commit` / `git push` | skip the hooks once |
| `.git-hooks-disabled` in the project root | turn all hooks off in this checkout |
| `PHPSTAN_FULL=1 git push` | analyse the whole project |
| `PHPSTAN_PATHS`, `PHPSTAN_EXCLUDE` | override the path globs for one run |

## Laravel lessons

The stack-neutral reasoning is in [docs/ci-practices.md](../docs/ci-practices.md).

### Tag DB-bound Unit tests `integration`, at class level

Pull requests run the Unit suite with `--exclude-group integration`; pushes run all of it.
Any `tests/Unit` file that uses `RefreshDatabase`, `DatabaseMigrations`,
`DatabaseTransactions`, `DatabaseTruncation` or `LazilyRefreshDatabase` must carry
`#[Group('integration')]` on the class. Untagged, a slow database test quietly joins the
fast lane. A tag on one method excludes only that method and leaves the class's other
database tests on the fast lane, so `check-unit-integration-group.sh` accepts only a
class-level tag. It looks for the traits in `use` statements, so a trait named in a comment
doesn't count.

### Every Feature entry in exactly one shard

The nightly Feature run is split into parallel shards, so its wall-clock time is the
slowest shard's. `check-feature-suite-split.sh` fails when a top-level directory or test
file under `tests/Feature` is in no shard, when an entry is in two shards, or when a shard
names an entry that no longer exists.

### Seed Postgres extensions into `template1`

`php artisan test --parallel` creates one database per worker from `template1`. Create
extensions such as `citext` and `postgis` in `template1` (and in the base test database)
before the run, so each worker's own `CREATE EXTENSION` migration does nothing. Otherwise
several workers create PostGIS at once and exhaust the lock table, which fails with
SQLSTATE 53200. The `postgres-extensions` input of `laravel-tests.yml` does this.

### `--parallel` before `--testsuite`

`php artisan test` calls `ignoreValidationErrors()`, so Symfony Console stops binding
options at the first one the command doesn't define. Written after `--testsuite`,
`--parallel` never binds: the run falls back to sequential PHPUnit, which then fails on the
unknown `--parallel` option. `laravel-tests.yml` always puts it first.

### Reload php-fpm after `php artisan optimize`

When opcache is set not to check timestamps, php-fpm workers keep the config cache and
bytecode they loaded, so a changed `.env` never takes effect. `laravel-deploy.yml` reloads
the service named in `php-fpm-service` after rebuilding the caches, and brings the app out
of maintenance mode with a `trap` whatever happens.

### Install no dev dependencies in production

Production deploys pass `--no-dev` to `composer install`. Staging keeps the dev
dependencies so debugging tools are available there.
