#!/usr/bin/env bash
# Sync this fork with upstream and re-apply the LAN patch end to end.
#
# Usage:
#   bash local/lan/sync-upstream.sh [upstream-ref]
#
#   upstream-ref  default: upstream/main
#
# The patch lives in the working tree, not in commits, so the sync must start
# from a clean tree: git refuses a merge that would overwrite locally modified
# files, and the patched files are exactly the ones upstream tends to touch.
# Flow: revert -> fetch + merge -> install (if manifests moved) -> re-apply
# (plain, falling back to 3-way) -> rebuild.
#
# The post-merge lefthook job also re-applies the patch; running it here as
# well keeps the script self-contained when hooks are disabled.
set -uo pipefail

REF="${1:-upstream/main}"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

if ! git remote get-url upstream >/dev/null 2>&1; then
  echo "sync: no 'upstream' remote. Add it first:" >&2
  echo "    git remote add upstream https://github.com/deepseek-ai/deepseek-harness.git" >&2
  exit 1
fi

echo "sync: reverting LAN patch (clean tree for the merge)..."
bash local/lan/revert.sh || {
  echo "sync: aborted — the tree is not cleanly revertible; resolve it first." >&2
  exit 1
}

BEFORE="$(git rev-parse HEAD)"
echo "sync: fetching and merging $REF..."
git fetch upstream
if git merge --no-edit "upstream/$REF" 2>/dev/null || git merge --no-edit "$REF"; then
  :
else
  echo "sync: merge stopped (conflicts or user abort). Resolve, then finish with:" >&2
  echo "    git rebase --continue   # or: git merge --continue" >&2
  echo "    bash local/lan/apply.sh" >&2
  exit 1
fi

if [ -n "$(git diff --name-only "$BEFORE" HEAD -- package.json pnpm-lock.yaml 'packages/*/package.json' 'packages/*/*/package.json' 'apps/*/package.json' 2>/dev/null)" ]; then
  echo "sync: dependency manifests changed; running pnpm install..."
  pnpm install || {
    echo "sync: pnpm install failed; finish manually (pnpm install && bash local/lan/apply.sh)." >&2
    exit 1
  }
fi

echo "sync: re-applying LAN patch and rebuilding..."
bash local/lan/apply.sh
STATUS=$?
if [ "$STATUS" -ne 0 ]; then
  echo "sync: upstream merge succeeded, but the LAN patch needs manual adaptation." >&2
  echo "      See local/lan/README.md (four gates) and regenerate local/lan/lan.patch." >&2
fi
exit "$STATUS"
