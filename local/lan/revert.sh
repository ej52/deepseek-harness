#!/usr/bin/env bash
# Revert the LAN patch from the working tree (inverse of apply.sh).
#
# Usage: bash local/lan/revert.sh
#
# Idempotent: a no-op with a message when the patch is not applied. Exits
# non-zero when the tree is partially patched (e.g. after a conflicted 3-way
# apply) so the caller knows manual cleanup is required before merging.
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel)"
PATCH="$ROOT/local/lan/lan.patch"
cd "$ROOT"

if git apply -R --check "$PATCH" >/dev/null 2>&1; then
  git apply -R "$PATCH"
  echo "lan patch: reverted; the tree is clean for upstream sync"
  exit 0
fi

if git diff --stat -- apps/web/src/main.ts \
    packages/bundle/web-app/src/startup.ts \
    packages/client/connection/src/client/index.ts \
    packages/client/connection/src/index.ts \
    packages/host/webserver/src/index.ts | grep -q .; then
  echo "lan patch: NOT cleanly revertible — the patched files carry local changes" >&2
  echo "  beyond the patch (or a 3-way apply left conflicts). Inspect with:" >&2
  echo "    git diff -- apps/web/src/main.ts packages/bundle/web-app/src/startup.ts" >&2
  echo "      packages/client/connection/src/client/index.ts" >&2
  echo "      packages/client/connection/src/index.ts packages/host/webserver/src/index.ts" >&2
  exit 1
fi

echo "lan patch: not applied, nothing to revert"
exit 0
