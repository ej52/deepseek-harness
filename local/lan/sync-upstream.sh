#!/usr/bin/env bash
# Sync this fork with upstream.
#
# Usage:
#   bash local/lan/sync-upstream.sh [upstream-ref]
#
#   upstream-ref  default: upstream/main
#
# The LAN changes are real commits on this branch, so the merge carries
# them; a conflict means upstream moved one of the four gate sites (see
# local/lan/README.md) — resolve by re-applying the gate, then continue.
set -uo pipefail

REF="${1:-upstream/main}"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

if ! git remote get-url upstream >/dev/null 2>&1; then
  echo "sync: no 'upstream' remote. Add it first:" >&2
  echo "    git remote add upstream https://github.com/deepseek-ai/deepseek-harness.git" >&2
  exit 1
fi

BEFORE="$(git rev-parse HEAD)"
echo "sync: fetching and merging $REF..."
git fetch upstream
if git merge --no-edit "upstream/$REF" 2>/dev/null || git merge --no-edit "$REF"; then
  :
else
  echo "sync: merge stopped (conflicts or user abort). Resolve, then finish with:" >&2
  echo "    git rebase --continue   # or: git merge --continue" >&2
  echo "    pnpm run build" >&2
  exit 1
fi

if [ -n "$(git diff --name-only "$BEFORE" HEAD -- package.json pnpm-lock.yaml 'packages/*/package.json' 'packages/*/*/package.json' 'apps/*/package.json' 2>/dev/null)" ]; then
  echo "sync: dependency manifests changed; running pnpm install..."
  pnpm install || {
    echo "sync: pnpm install failed; finish manually (pnpm install && pnpm run build)." >&2
    exit 1
  }
fi

echo "sync: rebuilding..."
pnpm run build || {
  echo "sync: build failed; finish manually." >&2
  exit 1
}
echo "sync: done."
