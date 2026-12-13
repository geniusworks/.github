# CI practices

The reasoning behind the workflows and hooks in this repository, written to carry into any
project whatever its stack. The Laravel-specific lessons are in
[laravel/README.md](../laravel/README.md).

## Three tiers of CI

Spend CI time where the result can change.

| Tier | Runs on | Checks |
|---|---|---|
| Fast | every pull request | static analysis of the changed files, fast unit tests, guard scripts |
| Full | pushes to the default and release branches | the full unit suite, including tests that need a database |
| Nightly | a schedule | dependency audits, whole-project static analysis, slow suites in parallel shards |

A dependency audit or a whole-project analysis gives the same answer all day, so running it
on every push buys nothing. A merge to the default branch is a pull request that already
passed the fast tier, so the static-analysis job can skip pushes.

Tiers stay honest only if tests land in the right one. Guard scripts that check placement
(a slow test tagged into the slow tier, every test directory assigned to a shard) run on
every pull request, so a misplaced test fails its own PR instead of silently slowing the
fast tier or going unrun until somebody notices.

## Scheduled runs at an odd minute

Schedule nightly workflows at an odd minute, such as `37 8 * * *`. GitHub delays or drops
scheduled runs at busy times, the top of the hour most of all. Scheduled runs use the
default branch, and failure notices go to whoever last changed the cron line.

## Commit messages follow Conventional Commits

A fixed subject format, `type(scope): description`, makes history searchable by kind of
change and lets tools build changelogs and choose version numbers: `feat` is a minor
release, `fix` a patch, and `!` or a `BREAKING CHANGE:` footer a major one. The `!` sits in
the subject so a breaking change shows in `git log --oneline`.

Three pieces make the format the easy path rather than a rule to remember:

- A template ([templates/gitmessage](../templates/gitmessage)) that opens in the editor
  with the format, the types and the trailers. Every line is a comment, so an unedited
  template leaves an empty message and git aborts the commit instead of recording the
  placeholder.
- A `commit-msg` hook ([templates/githooks/commit-msg](../templates/githooks/commit-msg))
  that rejects what can be checked mechanically: the subject's form and type, a missing
  description, a full stop, a subject over 72 characters, a missing blank line before the
  body. Over 50 characters, or body lines over 72, only warn: the first is a target, and
  body lines can hold URLs or pasted output that can't be wrapped. Imperative mood isn't
  checked, because no simple rule can tell "fix: add retry" from "fix: added retry"
  reliably for every verb.
- The hook skips messages git writes itself (`Merge …`, `Revert "…"`) and `fixup!`,
  `squash!` and `amend!` commits, which `git rebase --autosquash` folds away before they
  reach a shared branch.

The hook only runs where a developer has enabled it. If pull requests are squash-merged,
the pull request title becomes the commit subject, so the title needs the same format.
[`pr-title.yml`](../.github/workflows/pr-title.yml) checks it in CI by running the
project's own copy of the hook on the title, so CI and local commits apply the same rules,
including any types a project has added. It re-runs when the title is edited.

## Pre-push checks the push range

Git gives the pre-push hook one line per ref on standard input:
`<local ref> <local sha> <remote ref> <remote sha>`. The commits between the two shas are
what the push adds to the remote, which is the right set of files to check, rather than a
heuristic such as "the last N commits" or "only when more than ten files changed".

Two cases need handling:

- An all-zero local sha is a branch deletion. Nothing to check.
- An all-zero remote sha is a branch the remote has never seen. Check every commit on it
  that no remote branch already has (`git log <sha> --not --remotes=<remote>`).

Pass the checker only files inside the paths its own configuration covers. Otherwise the
hook checks files a full run never would, and fails on them. An environment variable (here
`PHPSTAN_FULL=1`) forces a full run.

Scoping at all is worth it when a full run is fast with a warm cache but slow with a cold
one, and the cache goes cold whenever the lock file or the checker's rules change.
Regressions in files the push didn't touch are left to CI.

## Pre-commit fixes style instead of rejecting

Formatting problems are fixed and the fixed files re-staged; the commit goes ahead. Only a
fix that fails stops the commit, and then the hook shows the diff. One exception: a file
that also has unstaged edits is not fixed and re-staged, because re-staging would sweep
those edits into the commit. The hook stops and names the file instead.

Every hook honours `SKIP_HOOKS=1` for a one-off bypass and a `.git-hooks-disabled` file to
turn the hooks off in a checkout.

Install hooks by pointing `core.hooksPath` at the repository's hook directory rather than
copying them into `.git/hooks`. Copies go stale when the hooks change; a path doesn't.

## A file named `NUL` means a broken command

On Windows, `> NUL` discards output. Run through a shell that doesn't know the device, as
under WSL or Git Bash, it creates a file called `NUL` instead, which then breaks Windows
checkouts. The pre-commit hook deletes one in the repository root and says so; the command
that made it needs fixing.

## Dependabot for security updates only

Set `open-pull-requests-limit: 0` on every ecosystem. Security updates are exempt from the
limit, so the result is security pull requests only. With version updates off, Dependabot also
stops trying to resolve private reusable workflows, which otherwise makes its github-actions
job fail. See [templates/dependabot.yml](../templates/dependabot.yml).

Security updates always target the default branch. `target-branch` applies only to version
updates, and an entry that sets it no longer applies its labels or commit prefixes to security
updates, so a security-only configuration leaves it out.

## Deploys put the service back however they end

A deploy that takes the service down for maintenance must bring it back up whether it
succeeds or fails. Do it with a shell `trap` on `EXIT`, and turn hang-up and termination
signals into an exit so the trap also runs when the SSH session is cut.

Give each environment a concurrency group with `cancel-in-progress: false`. GitHub keeps at
most one pending run per group and replaces it with each newer one, so a burst of pushes
still deploys only the latest. Cancelling a deploy that is already running would cut it off
partway through, possibly mid-migration.

After rebuilding configuration caches, reload the long-running workers (php-fpm, queue
workers, app servers). Workers that cache configuration or compiled code keep serving the
old version otherwise.
