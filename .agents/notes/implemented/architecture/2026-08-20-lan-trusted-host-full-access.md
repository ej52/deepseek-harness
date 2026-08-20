# Agent Note: Fork-local LAN posture — a trusted host is a full-access origin

Status: implemented

English | [中文](2026-08-20-lan-trusted-host-full-access.zh.md)

## Problem

This fork serves the Web UI from containers to LAN clients and through an SSL domain (`http://192.168.x.x:308x` directly, `https://<domain>` via a TLS reverse proxy). Upstream at `dsh-v0.1.0-rc.8` blocks that in four places:

1. The CLI rejects `--host 0.0.0.0`, but a container must bind beyond loopback for Docker port-publishing (the webserver schema already accepts `0.0.0.0`, and the Web runtime already derives port-less LAN IP literals into the fence for an all-interfaces bind).
2. The `/api` fence pins the configuration plane (`settings.*`, `credentials.*`, native dialogs, `llm.discoverModels`, preset management) to loopback even for a declared `trustedHosts` authority. An SSL domain arrives at the container as a trusted host, not loopback, so the settings page 403s from both the domain and any LAN origin.
3. The browser client attempts privileged RPCs only from loopback origins, so even a server that accepted a LAN origin would leave the settings UI in its process-local "memory" fallback.
4. `crypto.randomUUID` is secure-context-only, so a plain-HTTP LAN origin breaks client code that mints ids.

## Decision

Four fork-local changes, carried as **real commits on this branch** (the earlier working-tree `lan.patch` + apply/revert/sync scripts are retired; a fork sync now merges the gates automatically, with conflicts possible only at these four sites):

- **Host bind** — `packages/bundle/web-app/src/startup.ts` accepts `--host 0.0.0.0`. The bind address is not the access gate; the fence is.
- **One fence for every method** — `packages/client/connection/src/index.ts` passes the fence with the configured `trustedHosts` for all methods; the loopback pinning of the privileged set (and its now-dead short-circuit in the fetch handler, which the route fence made unreachable) is removed. A declared authority is a full-access origin: the fence stays a DNS-rebinding and cross-site defense, explicitly not authentication.
- **Page trust flag** — the node half taps the served index page with the configured authorities (`window.__DSH_TRUSTED_HOSTS__`, `src/trusted-page-flag.ts`), and the browser half (`src/client/index.ts`) treats a flagged hostname as trusted. The server remains the single authority: a page served without the flag stays conservative.
- **`crypto.randomUUID` fallback** — `apps/web/src/main.ts` installs a standards-shaped polyfill before any app code runs; no-op under HTTPS.

The `dsh-lan` image (`local/lan/docker/`) builds from a pinned fork ref with a production-only pnpm closure; the entrypoint always binds `0.0.0.0` and requires `DSH_TRUSTED_HOSTS` for the web surface. Two image-level decisions: the workspace declares `@deepseek-ai/cordis` (and most sibling packages) as peer+dev, which a prod-only closure does not link for every importer, so the runtime stage symlinks every workspace package into the root `node_modules` (one version each; package-local links still win); and the codex/claude-code subagent providers (~560 MB of third-party agent CLIs needing their own logins) are removed — presets ship those tools disabled, and enabling one fails loudly.

## Alternatives considered

- **Keep the loopback pinning and add real authentication** — rejected for this fork: authentication is a much larger upstream project, and the fence's own documentation calls the pinning "a fence beside an open gate" — `session.create` already takes an `agentPreset` over a default that carries bash, so any caller that may start a session can already run commands as the container process.
- **Client-side `https:` heuristic** (the earlier patch treated any HTTPS origin as trusted) — rejected: it does not cover plain-HTTP LAN origins, and it makes the client's trust decision diverge from the server's. The injected flag keeps the client exactly as permissive as the fence, per origin.
- **Working-tree patch with apply/revert scripts** (the previous fork mechanism) — rejected: every upstream sync had to revert, merge, and re-apply (3-way) the patch by hand. Real commits merge automatically; the patch file and its scripts are deleted.
- **Image from the published npm artifact plus a config overlay** — rejected: an artifact cannot carry the fence unpin, and the maintainers will not accept relaxing the `0.0.0.0` invariant upstream. The image therefore builds from the fork and tags `dsh-lan:<upstream-base-tag>+<fork-short-sha>`.
- **eth0 auto-detect bind** (the earlier entrypoint resolved the container's IP and passed it to `--host`) — rejected: with `0.0.0.0` accepted, the container's own IP is neither the address clients dial nor a useful fence input; the host-side port publication is the real reachability control.

## Consequences

- **A trusted host is a full-access origin**, documented as such: anyone who can reach a declared authority can read/write model settings and credentials and start sessions that run commands in the container. The deployment's protection is network placement (LAN-only reachability, an authenticating proxy for public domains), not the fence.
- The upstream [api browser-trust boundary note](2026-07-28-api-browser-trust-boundary.md) remains authoritative for the fence mechanism; this note supersedes its loopback-pinning half for this fork only.
- Sync conflicts are bounded to the four gate sites; the image is fork-specific and reproducible from a pinned `FORK_REF`.
