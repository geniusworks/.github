# Contributing

Thanks for helping. These are the defaults for every repository here; a repository's own
CONTRIBUTING.md or README takes precedence where it says something different.

## Before you start

- For anything larger than a small fix, open an issue first so we can agree on the approach.
- Security problems are reported privately: see [SECURITY.md](SECURITY.md).

## Making a change

1. Fork the repository and create a branch from the default branch.
2. Keep the change focused: one fix or feature per pull request.
3. A change in behaviour comes with a test that fails without it; a bug fix comes with a
   test that reproduces the bug.
4. Run the project's tests and linters before pushing. If the project has git hooks, enable
   them as its README describes.
5. Update the documentation the change affects in the same pull request.

## Pull requests

- Title the pull request like a commit subject (see Commits below); a squash merge uses it
  as one.
- Fill in the pull request template.
- Link the issue it resolves (`Closes #123`).
- CI must pass before review. If a check fails for a reason unrelated to your change, say so
  in the pull request.

## Commits

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org):

```
fix(upload): retry when the connection drops

Large uploads failed on flaky networks with no second attempt. Retry
three times with backoff before reporting the error.

Closes #123
```

- The subject is `type(scope): description`; the scope is optional. Types: `feat`, `fix`,
  `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.
- The description is in the imperative ("add", not "added"), lower case, with no full stop.
  Aim for 50 characters; 72 is the limit.
- A blank line separates the subject from the body. The body says what changed and why,
  wrapped at 72 characters.
- Mark a breaking change with `!` after the type or scope, a `BREAKING CHANGE:` footer, or
  both.

Where a repository ships a `.gitmessage` and a `commit-msg` hook, its setup script turns on
the template and checks each message as you commit.
