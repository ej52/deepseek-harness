# LAN access patch (fork-local)

Fork-local working-tree patch that lets the dsh Web UI be reached over a LAN
domain or IP (e.g. `https://dsh.razode.co.za` → reverse proxy →
`http://<lan-ip>:3080`). Upstream deliberately keeps the UI loopback-only;
this patch relaxes exactly four gates and nothing else. It is **not**
committed into the tree — `lan.patch` is applied to the working tree on
demand, so the fork stays clean for upstream syncs.

## Files

| File | Purpose |
|---|---|
| `lan.patch` | The full patch (5 source files). Regenerate after manual adaptation: `git diff > local/lan/lan.patch` |
| `apply.sh` | Idempotent apply: no-op if applied, plain `git apply`, then `git apply --3way` for context drift. Flags: `--auto` (hook mode, never fails the caller), `--no-build` (skip `pnpm run build`) |
| `revert.sh` | Idempotent revert; fails loudly on a partially patched tree |
| `sync-upstream.sh` | Full sync: revert → `git fetch upstream` + merge → `pnpm install` (if manifests moved) → re-apply → rebuild |
| `docker/` | Pre-patched Docker image per upstream tag (`Dockerfile`, `entrypoint.sh`, README) — users run the image instead of patching a checkout |

## Usage

```sh
bash local/lan/apply.sh                 # apply now (rebuilds the web client)
bash local/lan/revert.sh                # remove the patch
pnpm run sync:upstream                  # sync with upstream/main, then re-apply
bash local/lan/sync-upstream.sh upstream/<branch>   # other refs
```

Then run:

```sh
pnpm dsh web --host <lan-ip> --trusted-host <domain-or-ip>
```

`--trusted-host` must match the `Host` header the server receives (the domain
when a reverse proxy forwards it, the IP for direct access).

## Auto-patch on upstream sync

`lefthook.yml` registers `post-merge` and `post-rewrite` (rebase) jobs that
run `apply.sh --auto`: after any merge or rebase settles, the patch is
re-applied (3-way when upstream drifted) and the client is rebuilt. The hook
never fails the git operation; on adaptation failure it prints the steps and
you finish manually.

Prefer `pnpm run sync:upstream` for manual syncs: it reverts the patch first,
because `git merge` refuses to run over a dirty tree when upstream touched the
patched files.

## The four gates

1. **Host bind** — `packages/host/webserver/src/index.ts` widens the
   `host` schema from the `127.0.0.1 | 0.0.0.0` literals to any string;
   `packages/bundle/web-app/src/startup.ts` keeps rejecting the `0.0.0.0`
   wildcard but allows a specific IP.
2. **`/api` browser-trust fence** — `packages/client/connection/src/index.ts`
   checks privileged methods against the configured `trustedHosts` instead of
   a hardcoded empty (loopback-only) list. Without `--trusted-host`, behavior
   is unchanged.
3. **`crypto.randomUUID`** — `apps/web/src/main.ts` polyfills the secure-
   context-only Web Crypto function for plain-HTTP origins. No-op under
   HTTPS.
4. **Client settings mode** — `packages/client/connection/src/client/index.ts`
   treats an HTTPS page origin as trusted (`isLoopback`), so the settings
   mirror performs the `settings.describe` RPC instead of falling back to
   process-local "memory" mode ("settings are unavailable in this browser").
   The server-side Host fence (gate 2) remains the authoritative check.

Gates 2 and 4 both depend on the rebuild: the web client plugins are served
from built `lib/` artifacts, so always run `pnpm run build` after applying
(`apply.sh` does this).

## Adapting to upstream drift

When `apply.sh` reports a failed 3-way apply:

1. `git status` — clear any conflict markers the 3-way attempt left.
2. Re-apply each gate by hand (the patch is small; the gate list above is the
   map).
3. `git diff > local/lan/lan.patch` to regenerate.
4. `pnpm run build`.

## Security

The UI can execute arbitrary commands. Anyone who can reach the bound address
can drive the agent. Keep the domain LAN-internal, never port-forward 3080 to
the public internet, and put an authenticating reverse proxy in front if the
domain is ever publicly resolvable. `--host 0.0.0.0` stays rejected.
