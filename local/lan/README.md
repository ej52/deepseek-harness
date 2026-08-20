# LAN access (fork-local)

Fork-local changes that let the dsh Web UI be reached over a LAN IP or SSL
domain (e.g. `http://192.168.1.100:3081` directly, or
`https://dsh.razode.co.za` → TLS reverse proxy → container). Upstream
deliberately keeps the UI loopback-only; this fork relaxes exactly four
gates and nothing else.

## How it is carried

The changes are **real commits on this branch**, not a working-tree patch.
Syncing the fork with upstream (`pnpm run sync:upstream`) merges them
automatically; a conflict means upstream touched one of the four sites —
resolve it by re-applying the gate below.

## Files

| File | Purpose |
|---|---|
| `sync-upstream.sh` | `git fetch upstream` + merge, `pnpm install` if dependency manifests moved, rebuild |
| `docker/` | The `dsh-lan` image built from this branch: `Dockerfile`, `entrypoint.sh`, `compose.yaml` (dsh-1/dsh-2 reference), README |

## Usage

Run the image (see [docker/README.md](docker/README.md)):

```sh
docker run -d --name dsh-1 -p 3081:3080 \
  -e DSH_TRUSTED_HOSTS=192.168.1.100,dsh.razode.co.za \
  -v dsh-1-home:/home/dsh/.dsh -v /path/to/workspace:/workspace \
  dsh-lan:<tag>
```

Or run a checkout directly:

```sh
pnpm dsh web --host 0.0.0.0 --trusted-host <domain-or-ip>
```

`--trusted-host` must match the `Host` header the server receives (the
domain when a reverse proxy forwards it, the IP for direct access).

## The four gates

1. **Host bind** — `packages/bundle/web-app/src/startup.ts` accepts
   `--host 0.0.0.0`. The webserver schema already allows it, and the Web
   runtime already derives port-less LAN IP literals into the fence's
   `trustedHosts` for an all-interfaces bind.
2. **`/api` browser-trust fence** — `packages/client/connection/src/index.ts`
   applies one fence to every method: a declared `trustedHosts` authority is
   a full-access origin (the configuration plane answers for it as for
   loopback). The fence stays a DNS-rebinding/cross-site defense, not
   authentication.
3. **Page trust flag** — the same plugin taps the served index page with the
   configured authorities (`window.__DSH_TRUSTED_HOSTS__`,
   `src/trusted-page-flag.ts`), and the browser half
   (`src/client/index.ts`) treats a flagged hostname as trusted, so the
   settings mirror performs the RPC from LAN/HTTPS origins instead of
   falling back to process-local "memory" mode. The server-side Host fence
   remains the authoritative gate.
4. **`crypto.randomUUID`** — `apps/web/src/main.ts` polyfills the
   secure-context-only Web Crypto function for plain-HTTP origins. No-op
   under HTTPS.

## Security

The UI can execute arbitrary commands. Anyone who can reach a trusted
authority can drive the agent and read or write its settings and
credentials. Keep the domain LAN-internal, never port-forward to the public
internet, and put an authenticating reverse proxy in front if the domain is
ever publicly resolvable.
