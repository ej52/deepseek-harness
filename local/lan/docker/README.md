# dsh-lan Docker image

A pre-patched dsh Web UI image: the upstream source at a pinned release tag
plus `../lan.patch` baked in at build time. Users pull (or `docker save` /
`load`) the image instead of cloning, patching, and building.

## Build

```sh
docker build -f local/lan/docker/Dockerfile \
  --build-arg UPSTREAM_TAG=dsh-v0.1.0-rc.8 \
  -t dsh-lan:0.1.0-rc.8 local/lan
```

- `UPSTREAM_TAG` — upstream release tag, prefixed `dsh-v<version>`
  (verify with `git ls-remote --tags https://github.com/deepseek-ai/deepseek-harness.git`).
- The build clones the tag, applies `../lan.patch`, runs `pnpm install` +
  `pnpm run build`, and ships the built workspace tree (source + `lib/` +
  the pnpm closure, `.git` removed). pnpm's workspace links are relative
  symlinks, so the tree is relocatable as a unit.
- The image is reproducible from `(UPSTREAM_TAG, lan.patch)` alone; the
  build context carries nothing else.
- Expect a 1.5–2 GB image. `pnpm deploy` was not used: its legacy mode
  copies only the deploy target's direct workspace dependencies and drops
  the transitive closure (the web frontend and the core agent spine).

## Run

```sh
docker run -d --name dsh \
  -p 3080:3080 \
  -e DSH_TRUSTED_HOSTS=dsh.razode.co.za \
  -v ~/.dsh:/home/dsh/.dsh \
  -v /path/to/workspace:/workspace \
  dsh-lan:0.1.0-rc.8
```

| Env | Default | Meaning |
|---|---|---|
| `DSH_TRUSTED_HOSTS` | *(required)* | Comma-separated `Host` authorities the `/api` browser-trust fence accepts — the domain your reverse proxy forwards and/or client IPs. Boot fails loudly if unset, because an untrusted image 403s every settings call. |
| `DSH_HOST` | `auto` | Bind address. `auto` resolves the container's first non-internal IPv4 (what Docker port-mapping delivers). A specific IP also works; `0.0.0.0` stays rejected (upstream safety invariant). |
| `DSH_PORT` | `3080` | Listen port inside the container. |
| `DSH_HOME` | `/home/dsh/.dsh` | Settings, credentials, sessions — mount a volume here to persist them. |

`/workspace` is the agent's working directory — mount the project it should
operate on.

## Plugin installs (`dsh plugin add`)

The runtime stage ships pnpm pinned to the workspace's `packageManager`
version (11.7.0) plus the node-gyp toolchain (python3/make/g++) for profile
plugins with approved native build scripts. An unpinned pnpm (e.g. corepack
drifting to the latest release) breaks profiles created by another version.

The pnpm content-addressable store is pinned to `$DSH_HOME/pnpm-store`
(via `npm_config_store_dir` in the entrypoint) so profile `node_modules`
hard-links survive container recreation.

**Profiles created outside the container** (e.g. by a host checkout sharing
the `DSH_HOME` volume) are linked from a different store and fail the first
install with `ERR_PNPM_UNEXPECTED_STORE`. Re-link once:

```sh
docker exec -e npm_config_store_dir=/home/dsh/.dsh/pnpm-store <container> \
  sh -c 'cd /home/dsh/.dsh/profiles/<name> && pnpm install --config.confirm-modules-purge=false'
```

## Verified

Against `dsh-v0.1.0-rc.8` with a TLS reverse proxy in front
(`https://dsh.razode.co.za` → proxy → host `:3080` → container):

- page load 200; privileged `settings.describe` 200; untrusted `Host` 403
- the served client bundle carries the HTTPS-origin settings fix (gate 4)
- boot refuses to start without `DSH_TRUSTED_HOSTS`
- `dsh plugin add dsh-context --profile web` installs and reconciles the
  profile manifest (after the one-time store re-link for a host-created
  profile)

## Notes

- **Sandbox**: the in-container landlock runner may be unavailable to an
  unprivileged container, and dsh's sandbox is fail-closed. The container
  itself is the confinement boundary; if the agent needs command execution
  and the sandbox reports unavailable, that is the expected posture here —
  the blast radius is the container plus its mounted volumes.
- **Security**: the UI executes arbitrary commands. Anyone who can reach the
  published port drives your agent. Keep the domain LAN-internal, never
  port-publish to untrusted networks, and put an authenticating reverse
  proxy in front if the domain is ever publicly resolvable.
- **Upgrades**: build the new tag, `docker stop && docker rm` the old
  container, re-run with the new image. The `~/.dsh` volume carries
  settings/credentials/sessions across.
