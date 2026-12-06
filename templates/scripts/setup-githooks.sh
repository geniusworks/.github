#!/usr/bin/env bash
# Points git at the project's .githooks directory, so the hooks run straight from
# the repository and stay current when they change: nothing is copied into .git/hooks.
# If the project has a .gitmessage, also makes it this clone's commit message template.
#
# Usage: ./scripts/setup-githooks.sh [--force]
#   --force   replace an existing core.hooksPath that points somewhere else
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

if ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo -e "${RED}Error: not in a git repository${NC}" >&2
    exit 1
fi

ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"

if [[ ! -d .githooks ]]; then
    echo -e "${RED}Error: no .githooks directory in $ROOT${NC}" >&2
    exit 1
fi

current=$(git config --local --get core.hooksPath || true)
if [[ -n "$current" && "$current" != ".githooks" && $FORCE -eq 0 ]]; then
    echo -e "${YELLOW}core.hooksPath is already set to '$current'. Use --force to replace it.${NC}" >&2
    exit 1
fi

chmod +x .githooks/* 2>/dev/null || true
git config --local core.hooksPath .githooks

echo -e "${GREEN}Git hooks enabled from .githooks/${NC}"

if [[ -f .gitmessage ]]; then
    git config --local commit.template "$ROOT/.gitmessage"
    echo -e "${GREEN}Commit message template set to .gitmessage${NC}"
fi

echo "  Bypass once:   SKIP_HOOKS=1 git commit   (or git push)"
echo "  Disable:       touch .git-hooks-disabled"
echo "  Remove:        git config --local --unset core.hooksPath"
