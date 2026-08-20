# dsh-lan: the dsh Web UI (and headless) from the fork, LAN/SSL ready.
#
#   docker build -f local/lan/docker/Dockerfile \
#     --build-arg FORK_REF=<fork-commit-sha> \
#     -t dsh-lan:<upstream-base-tag>+<fork-short-sha> local/lan
#
# The build stage clones the pinned fork ref — the fork carries the LAN
# changes as real commits, so a fork sync merges them without re-applying
# anything — installs, and builds the workspace. The runtime stage carries
# the built tree and a PRODUCTION-ONLY pnpm closure: the prod install runs in
# the runtime stage itself, so the dev toolchain (typescript, vitest, tsdown,
# vite) never enters the image.

ARG NODE_VERSION=24

FROM node:${NODE_VERSION}-slim AS build
ARG FORK_URL=https://github.com/ej52/deepseek-harness.git
ARG FORK_REF=master
RUN apt-get update \
  && apt-get install -y --no-install-recommends git ca-certificates \
  && rm -rf /var/lib/apt/lists/*
RUN npm install -g pnpm@11.7.0
WORKDIR /src
RUN git clone --depth 1 --branch "${FORK_REF}" "${FORK_URL}" .
# CI=true keeps the postinstall lefthook installer out of the image.
ENV CI=true
RUN pnpm install --frozen-lockfile
RUN pnpm run build
# Trim dev residue before the copy: the runtime runs built lib/ plus the prod
# closure, so git history, repo docs, test directories, and test artifacts
# are not needed. patches/ stays — the lockfile applies the node-pty patch at
# install time. examples/ is dev-only runnable leaves.
RUN rm -rf .git docs .agents coverage examples \
  && find packages vendor apps -type d -name tests -prune -exec rm -rf {} + \
  && find . -name node_modules -prune -exec rm -rf {} +

FROM node:${NODE_VERSION}-slim
# The container is the confinement boundary: an unprivileged container may
# not expose the landlock runner, and the agent's blast radius is the
# container plus its mounted volumes. Do not port-publish to untrusted
# networks; put an authenticating reverse proxy in front.
# pnpm is required at runtime by `dsh plugin` (profile installs). Pin the
# workspace's packageManager version: an unpinned/corepack pnpm drifts to the
# latest release, and a profile created by another pnpm major fails with
# ERR_PNPM_UNEXPECTED_STORE. The node-gyp toolchain covers profile plugins
# with approved native build scripts (e.g. node-pty). tini forwards signals
# and reaps the agent's shell/PTY grandchildren.
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 make g++ tini \
  && rm -rf /var/lib/apt/lists/* \
  && npm install -g pnpm@11.7.0
ENV DSH_HOME=/home/dsh/.dsh
COPY --from=build /src /opt/dsh
COPY docker/entrypoint.sh /entrypoint.sh
# The production-only closure: workspace links plus every package's
# production dependencies. The store is the hard-link source of
# node_modules — safe to remove after the install.
#
# The root postinstall (lefthook installer) imports the lefthook
# devDependency, which the prod closure does not carry — strip the script;
# git hooks are meaningless in an image.
#
# The workspace declares @deepseek-ai/cordis (and most sibling packages) as
# peer+dev, so the prod closure links them only where a package declares them
# as production dependencies. Symlink every workspace package into the root
# node_modules so Node's upward lookup resolves it from any importer;
# package-local links still take precedence, and there is exactly one
# version of each package (the workspace itself).
#
# The codex and claude-code subagent providers bundle third-party agent CLIs
# (~560 MB) that require their own logins; a DeepSeek deployment does not use
# them. Remove the providers and their closures — presets ship those tools
# disabled, and enabling one fails loudly at session start.
RUN cd /opt/dsh \
  && node -e "const p=require('./package.json');delete p.scripts.postinstall;require('fs').writeFileSync('package.json',JSON.stringify(p,null,2)+'\n')" \
  && pnpm install --prod --frozen-lockfile \
  && rm -rf "$(pnpm store path)" /root/.cache \
  && rm -rf packages/subagent/subagent-codex packages/subagent/subagent-claude-code \
    node_modules/.pnpm/@openai+codex* node_modules/.pnpm/@anthropic-ai+claude-agent-sdk* \
  && for d in vendor/*/ packages/*/*/ apps/*/; do \
       [ -f "$d/package.json" ] || continue; \
       name=$(node -p "require(\"./$d/package.json\").name" 2>/dev/null) || continue; \
       case "$name" in \
         @*) scope="${name%%/*}"; mkdir -p "node_modules/$scope"; target="../../${d%/}";; \
         *)  target="../${d%/}";; \
       esac; \
       ln -sfn "$target" "node_modules/$name"; \
     done \
  && chmod +x /entrypoint.sh \
  && mkdir -p /home/dsh/.dsh /workspace \
  && chown -R node:node /opt/dsh /home/dsh /workspace
USER node
WORKDIR /workspace
EXPOSE 3080
ENTRYPOINT ["/usr/bin/tini", "--", "/entrypoint.sh"]
CMD ["web"]
