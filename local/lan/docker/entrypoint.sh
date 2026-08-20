#!/usr/bin/env bash
# dsh-lan container entrypoint: expand the ENV interface into dsh web flags.
#
#   DSH_PORT            listen port (default 3080)
#   DSH_HOST            bind address (default auto = the container's eth0 IP;
#                       0.0.0.0 stays rejected — upstream safety invariant)
#   DSH_TRUSTED_HOSTS   required; comma-separated Host authorities the /api
#                       browser-trust fence accepts (the domain your reverse
#                       proxy forwards, and/or client IPs)
set -euo pipefail

PORT="${DSH_PORT:-3080}"
HOST="${DSH_HOST:-auto}"
TRUSTED="${DSH_TRUSTED_HOSTS:-}"

# Pin the pnpm content-addressable store to the DSH_HOME volume: profile
# node_modules hard-link from it, so plugin installs survive container
# recreation and never fight a store path that differs per environment
# (ERR_PNPM_UNEXPECTED_STORE). A profile created outside the container must
# be re-linked once with `pnpm install` in its directory.
export npm_config_store_dir="${DSH_HOME}/pnpm-store"

if [ "$HOST" = "auto" ]; then
  HOST="$(node -e '
    const nets = Object.values(require("node:os").networkInterfaces()).flat()
    const ip = nets.find(entry => entry.family === "IPv4" && !entry.internal)?.address
    if (!ip) { console.error("dsh-lan: no non-internal IPv4 address found"); process.exit(1) }
    console.log(ip)')"
fi
if [ "$HOST" = "0.0.0.0" ]; then
  echo "dsh-lan: DSH_HOST=0.0.0.0 is not supported (upstream safety invariant)." >&2
  echo "  Set DSH_HOST to a specific IP, or leave it unset for auto-detect." >&2
  exit 1
fi
if [ -z "$TRUSTED" ]; then
  echo "dsh-lan: DSH_TRUSTED_HOSTS is required — the /api fence 403s every" >&2
  echo "  settings call without it. Pass the Host header your clients send, e.g.:" >&2
  echo "    -e DSH_TRUSTED_HOSTS=dsh.razode.co.za" >&2
  echo "    -e DSH_TRUSTED_HOSTS=dsh.example.com,192.168.1.100" >&2
  exit 1
fi

args=(web --host "$HOST" --port "$PORT" --no-open)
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
