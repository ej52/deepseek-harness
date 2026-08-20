#!/usr/bin/env bash
# Idempotently apply the LAN patch (local/lan/lan.patch) to the working tree.
#
# Usage:
#   bash local/lan/apply.sh [--auto] [--no-build]
#
#   --auto      hook mode: report outcomes but always exit 0, so a patch that
#               needs manual adaptation never breaks the git operation that
#               triggered the hook.
#   --no-build  skip the `pnpm run build` after a successful apply. The web
#               client plugins are served from built lib/ artifacts, so a
#               skipped build leaves the running UI on the previous behavior.
#
# Strategy:
#   1. Already applied (reverse check passes) -> no-op.
#   2. Clean context match -> plain `git apply`.
#   3. Context drift (upstream moved) -> `git apply --3way`, which merges the
#      patch against the recorded base blobs and usually resolves comment-only
#      or nearby changes automatically.
#   4. Otherwise -> fail (or warn in --auto mode) with adaptation guidance.
set -uo pipefail

AUTO=0
BUILD=1
for arg in "$@"; do
  case "$arg" in
    --auto) AUTO=1 ;;
    --no-build) BUILD=0 ;;
    rebase|am|cherry-pick) : ;; # post-rewrite payload forwarded by lefthook; ignored
    *) echo "apply.sh: unknown argument: $arg" >&2; exit 2 ;;
  esac
done

ROOT="$(git rev-parse --show-toplevel)"
PATCH="$ROOT/local/lan/lan.patch"
if [ ! -f "$PATCH" ]; then
  echo "apply.sh: patch not found: $PATCH" >&2
  [ "$AUTO" -eq 1 ] && exit 0 || exit 1
fi
cd "$ROOT"

if git apply -R --check "$PATCH" >/dev/null 2>&1; then
  echo "lan patch: already applied, nothing to do"
  exit 0
fi

if git apply --check "$PATCH" >/dev/null 2>&1; then
  git apply "$PATCH"
  echo "lan patch: applied cleanly"
elif git apply --3way "$PATCH" >/dev/null 2>&1; then
  echo "lan patch: applied via 3-way merge (upstream context drifted)"
else
  echo "lan patch: FAILED to apply; upstream moved the patched code." >&2
  echo "  1. Resolve any conflict markers left by the 3-way attempt (git status)." >&2
  echo "  2. Re-apply the change manually, following the four gates in local/lan/README.md." >&2
  echo "  3. Regenerate the patch: git diff > local/lan/lan.patch" >&2
  [ "$AUTO" -eq 1 ] && exit 0 || exit 1
fi

if [ "$BUILD" -eq 1 ]; then
  echo "lan patch: rebuilding (pnpm run build) so the web client picks up the change..."
  if pnpm run build >/dev/null 2>&1; then
    echo "lan patch: build complete"
  else
    echo "lan patch: WARNING: pnpm run build failed; run it manually." >&2
    [ "$AUTO" -eq 1 ] || exit 1
  fi
fi
exit 0
