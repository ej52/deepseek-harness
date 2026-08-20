#!/usr/bin/env bash
# dsh-lan container entrypoint: expand the ENV interface into dsh web flags.
#
#   DSH_PORT            listen port (default 3080)
#   DSH_TRUSTED_HOSTS   required for the web surface; comma-separated Host
#                       authorities the /api fence accepts — the domain your
#                       reverse proxy forwards and/or the IPs clients dial.
#                       Port-less entries match any port, so one value serves
#                       every per-instance host port.
#
# The container always binds 0.0.0.0: the host-side port publication is the
# real reachability control, and the /api fence (not the bind address) is
# the access gate. Non-web commands (headless, ACP, `dsh plugin`) pass
# through unchanged.
set -euo pipefail

if [ "${1:-}" != "web" ]; then
  exec node /opt/dsh/apps/cli/lib/bin.js "$@"
fi

PORT="${DSH_PORT:-3080}"
TRUSTED="${DSH_TRUSTED_HOSTS:-}"
if [ -z "$TRUSTED" ]; then
  echo "dsh-lan: DSH_TRUSTED_HOSTS is required for the web surface — the /api" >&2
  echo "  fence 403s every request from an untrusted Host. Pass the Host" >&2
  echo "  authorities your clients send, e.g.:" >&2
  echo "    -e DSH_TRUSTED_HOSTS=192.168.1.100,dsh.razode.co.za" >&2
  exit 1
fi

# Pin the pnpm content-addressable store to the DSH_HOME volume: profile
# node_modules hard-link from it, so plugin installs survive container
# recreation and never fight a store path that differs per environment
# (ERR_PNPM_UNEXPECTED_STORE). A profile created outside the container must
# be re-linked once with `pnpm install` in its directory.
export npm_config_store_dir="${DSH_HOME}/pnpm-store"

args=(web --host 0.0.0.0 --port "$PORT" --no-open)
IFS=',' read -ra entries <<< "$TRUSTED"
for entry in "${entries[@]}"; do
  host="${entry# }"
  host="${host% }"
  if [ -z "$host" ]; then
    continue
  fi
  args+=(--trusted-host "$host")
done

exec node /opt/dsh/apps/cli/lib/bin.js "${args[@]}"
