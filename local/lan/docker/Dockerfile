# Fork-local: dsh Web UI with the LAN patch baked in.
#
#   docker build -f local/lan/docker/Dockerfile \
#     --build-arg UPSTREAM_TAG=dsh-v0.1.0-rc.8 \
#     -t dsh-lan:0.1.0-rc.8 local/lan
#
# The build stage clones the pinned upstream tag, applies local/lan/lan.patch,
# and builds the workspace. The runtime stage carries the built workspace
# tree (source + built lib/ + the pnpm node_modules closure) with .git
# removed. pnpm's workspace links are relative symlinks, so the tree is
# relocatable as a unit. (pnpm deploy was not used: its legacy mode copies
# only the deploy target's DIRECT workspace dependencies and drops the
# transitive closure — e.g. the web frontend and the core agent spine.)
#
# The context (local/lan) is trimmed to the patch + entrypoint by
# .dockerignore; the upstream source enters through the clone, so the image
# is reproducible from (UPSTREAM_TAG, lan.patch) alone.

ARG NODE_VERSION=24

FROM node:${NODE_VERSION}-slim AS build
# Upstream release tags are prefixed: dsh-v<version> (e.g. dsh-v0.1.0-rc.8).
ARG UPSTREAM_TAG=dsh-v0.1.0-rc.8
RUN apt-get update \
  && apt-get install -y --no-install-recommends git ca-certificates \
  && rm -rf /var/lib/apt/lists/*
RUN npm install -g pnpm@11.7.0
WORKDIR /src
RUN git clone --depth 1 --branch "${UPSTREAM_TAG}" \
      https://github.com/deepseek-ai/deepseek-harness.git .
COPY lan.patch /tmp/lan.patch
RUN git apply /tmp/lan.patch
# CI=true keeps the postinstall lefthook installer out of the image.
ENV CI=true
RUN pnpm install --frozen-lockfile
RUN pnpm run build
RUN rm -rf /src/.git

FROM node:${NODE_VERSION}-slim
# The container is the confinement boundary: an unprivileged container may
# not expose the landlock runner, and the agent's blast radius is the
# container plus its mounted volumes. Do not port-publish to untrusted
# networks; put an authenticating reverse proxy in front.
# pnpm is required at runtime by `dsh plugin` (profile installs). Pin the
# workspace's packageManager version: an unpinned/corepack pnpm drifts to the
# latest release, and a profile created by another pnpm major fails with
# ERR_PNPM_UNEXPECTED_STORE. The node-gyp toolchain covers profile plugins
# with approved native build scripts (e.g. node-pty).
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 make g++ \
  && rm -rf /var/lib/apt/lists/* \
  && npm install -g pnpm@11.7.0
ENV DSH_HOME=/home/dsh/.dsh
WORKDIR /workspace
COPY --from=build /src /opt/dsh
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 3080
ENTRYPOINT ["/entrypoint.sh"]
