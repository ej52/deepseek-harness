# Agent Note: Fork-local LAN posture — a trusted host is a full-access origin

Status: implemented

[English](2026-08-20-lan-trusted-host-full-access.md) | 中文

## Problem

本 fork 从容器向 LAN 客户端以及经由 SSL 域名（`http://192.168.x.x:308x` 直连，`https://<domain>` 经 TLS 反向代理）提供 Web UI。上游 `dsh-v0.1.0-rc.8` 在四处挡住了这种部署：

1. CLI 拒绝 `--host 0.0.0.0`，但容器必须绑定回环以外才能被 Docker 端口发布（webserver 模式本就接受 `0.0.0.0`，Web 运行时对全接口绑定也早已把不带端口的 LAN IP 字面量派生进围栏）。
2. `/api` 围栏把配置面（`settings.*`、`credentials.*`、原生对话框、`llm.discoverModels`、预设管理）钉死在回环，即使请求来自已声明的 `trustedHosts` 权威。SSL 域名到达容器时是受信主机而非回环，因此设置页在域名和任何 LAN 来源下都 403。
3. 浏览器客户端只在回环来源下尝试特权 RPC，所以即便服务器接受了 LAN 来源，设置 UI 仍会退回进程本地"内存"模式。
4. `crypto.randomUUID` 仅限安全上下文，纯 HTTP 的 LAN 来源会破坏客户端生成 id 的代码。

## Decision

四项 fork 本地变更，以**本分支上的真实提交**承载（此前的工作树 `lan.patch` + apply/revert/sync 脚本已退役；fork 同步现在自动合并这些门，冲突只可能出现在这四处）：

- **主机绑定** — `packages/bundle/web-app/src/startup.ts` 接受 `--host 0.0.0.0`。绑定地址不是访问门；围栏才是。
- **所有方法共用一道围栏** — `packages/client/connection/src/index.ts` 对所有方法以配置的 `trustedHosts` 执行围栏；特权方法集的回环钉死（以及其在 fetch 处理器中已被路由围栏变成不可达的死短路）被移除。已声明的权威是全访问来源：围栏仍是 DNS 重绑定与跨站防御，明确不是认证。
- **页面信任标记** — 节点半部把配置的权威注入所服务的索引页（`window.__DSH_TRUSTED_HOSTS__`，`src/trusted-page-flag.ts`），浏览器半部（`src/client/index.ts`）把带标记的主机名视为受信。服务器仍是唯一权威：未带标记的页面保持保守。
- **`crypto.randomUUID` 兜底** — `apps/web/src/main.ts` 在任何应用代码运行前安装标准形态的 polyfill；HTTPS 下为空操作。

`dsh-lan` 镜像（`local/lan/docker/`）从固定 fork ref 构建，pnpm 闭包仅含生产依赖；entrypoint 恒绑定 `0.0.0.0`，web 面要求 `DSH_TRUSTED_HOSTS`。两项镜像层决策：workspace 将 `@deepseek-ai/cordis`（及大多数兄弟包）声明为 peer+dev，纯生产闭包不会为每个导入方建立链接，因此运行时阶段把每个 workspace 包符号链接进根 `node_modules`（各只有一个版本；包内链接仍优先）；codex/claude-code 子代理 provider（约 560 MB 需各自登录的第三方 agent CLI）被移除——预设中这些工具默认禁用，启用会在会话启动时明确失败。

## Alternatives considered

- **保留回环钉死并引入真正的认证** — 本 fork 拒绝：认证是更大的上游工程，且围栏自身文档称钉死是"敞开的门旁的一道篱笆"——`session.create` 本就接受带 bash 默认值的 `agentPreset`，任何能创建会话的调用者已能以容器进程身份执行命令。
- **客户端 `https:` 启发式**（旧补丁把任何 HTTPS 来源视为受信）— 拒绝：不覆盖纯 HTTP 的 LAN 来源，且客户端信任决策与服务器脱钩。注入标记让客户端与围栏逐来源地同样宽松。
- **工作树补丁 + apply/revert 脚本**（旧机制）— 拒绝：每次上游同步都要手工 revert、merge、(3-way) 重放补丁。真实提交自动合并；补丁文件与脚本已删除。
- **从已发布 npm 工件加配置 overlay 构建镜像** — 拒绝：工件无法承载围栏解钉，维护者也不会接受放宽 `0.0.0.0` 不变量。镜像因此从 fork 构建，标签为 `dsh-lan:<上游基线标签>+<fork 短 sha>`。
- **eth0 自动探测绑定**（旧 entrypoint 解析容器 IP 传给 `--host`）— 拒绝：接受 `0.0.0.0` 后，容器自身 IP 既非客户端拨号的地址，也非有用的围栏输入；主机侧端口发布才是真正的可达性控制。

## Consequences

- **受信主机即全访问来源**，并如此文档化：任何能到达已声明权威的人都能读写模型设置与凭据、创建在容器内执行命令的会话。部署的防护来自网络位置（仅限 LAN 可达、公网域前置认证代理），而非围栏。
- 上游 [api 浏览器信任边界注记](2026-07-28-api-browser-trust-boundary.md) 对围栏机制仍然权威；本注记仅在本 fork 内取代其回环钉死半部。
- 同步冲突被限制在四个门的位置；镜像 fork 专属，可由固定的 `FORK_REF` 复现。
