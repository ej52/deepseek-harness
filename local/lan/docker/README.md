# dsh-lan Docker image

The dsh Web UI (and headless) from the fork, ready for LAN IP and SSL-domain
access. The fork carries the LAN changes as real commits, so the image builds
from a fork ref with nothing to re-apply:

- the `/api` browser-trust fence treats a declared `--trusted-host` authority
  as a **full-access origin** (settings, credentials, and session creation
  answer for it exactly as for loopback);
- the served page carries the configured authorities as a trust flag, so the
  browser client attempts privileged RPCs from LAN/HTTPS origins;
- `dsh web --host 0.0.0.0` is accepted (container and LAN deployments bind
  all interfaces; the fence, not the bind address, is the access gate);
- a `crypto.randomUUID` fallback keeps the client working on plain-HTTP
  origins (the function is secure-context-only).

## Build

```sh
docker build -f local/lan/docker/Dockerfile \
  --build-arg FORK_REF=<fork-commit-sha> \
  -t dsh-lan:<upstream-base-tag>+<fork-short-sha> local/lan
```

- `FORK_REF` — a commit SHA on the fork (default: its `master`). Pin the SHA
  so an image is reproducible; the tag scheme records the upstream base tag
  the fork was synced against plus the fork commit, e.g.
  `dsh-lan:v0.1.0-rc.8+a1b2c3d`.
- The build clones the fork, runs `pnpm install` + `pnpm run build`, trims
  dev residue, and the runtime stage installs the **production-only** pnpm
  closure (the dev toolchain never enters the image).
- Multi-arch: build with `docker buildx build --platform linux/amd64,linux/arm64`
  for hosts on both architectures.

## Run

```sh
docker run -d --name dsh-1 \
  -p 3081:3080 \
  -e DSH_TRUSTED_HOSTS=192.168.1.100,dsh.razode.co.za \
  -v dsh-1-home:/home/dsh/.dsh \
  -v /path/to/workspace:/workspace \
  dsh-lan:v0.1.0-rc.8+a1b2c3d
```

| Env | Default | Meaning |
|---|---|---|
| `DSH_TRUSTED_HOSTS` | *(required for web)* | Comma-separated `Host` authorities the `/api` fence accepts — the domain your reverse proxy forwards and/or the IPs clients dial. Port-less entries match any port. Boot fails loudly if unset, because without it the fence 403s every non-loopback request. |
| `DSH_PORT` | `3080` | Listen port inside the container. The host port is your `-p` choice. |

`DSH_HOME` is fixed at `/home/dsh/.dsh` inside the container; only the
host-side volume or bind target varies. `/workspace` is the agent's working
directory.

### Multiple independent instances

`compose.yaml` in this directory is the reference: `dsh-1` and `dsh-2` run
the same image with per-container named volumes (`dsh-1-home`, `dsh-2-home`)
and distinct host ports (3081, 3082). Each instance's settings, credentials,
sessions, profiles, and plugin installs are independent — the pnpm store
lives inside `DSH_HOME`, so a plugin installed in one instance does not
appear in the other. Workspace mounts are left to you: the same directory
for both, or one per instance.

### Headless

The same image runs headless or ACP — anything that is not `web` passes
through to the CLI:

```sh
docker run --rm \
  -e DEEPSEEK_API_KEY \
  -v dsh-1-home:/home/dsh/.dsh \
  -v /path/to/workspace:/workspace \
  dsh-lan:v0.1.0-rc.8+a1b2c3d \
  --profile headless "summarize this repository"
```

## Not in the image

The codex and claude-code subagent providers are removed from the runtime
stage: they bundle third-party agent CLIs (~560 MB) that require their own
logins. The agent presets ship those tools disabled; enabling one fails
loudly at session start. Everything DeepSeek-based — including the
in-process and ACP subagent backends — is present.

## Plugin installs (`dsh plugin add`)

The runtime stage ships pnpm pinned to the workspace's `packageManager`
version (11.7.0) plus the node-gyp toolchain (python3/make/g++) for profile
plugins with native build scripts. The pnpm content-addressable store is
pinned to `$DSH_HOME/pnpm-store` (via `npm_config_store_dir` in the
entrypoint) so profile `node_modules` hard-links survive container
recreation.

**Profiles created outside the container** (e.g. by a host checkout sharing
the `DSH_HOME` volume) are linked from a different store and fail the first
install with `ERR_PNPM_UNEXPECTED_STORE`. Re-link once:

```sh
docker exec -e npm_config_store_dir=/home/dsh/.dsh/pnpm-store <container> \
  sh -c 'cd /home/dsh/.dsh/profiles/<name> && pnpm install --config.confirm-modules-purge=false'
```

## Security

**A trusted host is a full-access origin.** The `/api` fence is a
DNS-rebinding and cross-site defense, **not authentication**: anyone who can
reach a trusted authority can read and write model settings and credentials
and start sessions that run commands in the container. Keep the reachability
LAN-internal, never port-publish to untrusted networks, and put an
authenticating TLS reverse proxy in front if the domain is ever publicly
resolvable. The proxy must preserve the `Host` header and upgrade
WebSockets — the fence reads `Host`, and the event streams are WebSocket
downlinks.

**Sandbox**: the in-container landlock runner may be unavailable to an
unprivileged container, and dsh's sandbox is fail-closed. The container
itself is the confinement boundary; the agent's blast radius is the
container plus its mounted volumes.

## Upgrades

Sync the fork with upstream (the LAN commits merge automatically — see
[../README.md](../README.md)), then build the new tag, `docker stop &&
docker rm` the old container, and re-run with the new image. The `DSH_HOME`
volume carries settings/credentials/sessions across.
