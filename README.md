# Claude Code Auditor (Web)

基于 [Claude Code](https://docs.anthropic.com/en/docs/claude-code) 的代码审计 / CTF 工作站 Docker 镜像，带 Omnigent Web UI。

这是一个专用镜像, 目前打算给代码审计使用, 直接把源码通过 filebrowser 传上去以后, 启动 `claude` / `iclaude`, 描述项目结构等, 达到开箱即用的目的。镜像不安装 Node.js/npm、Codex 或 npm 版 Claude Code；Claude Code CLI 直接复用 Omnigent 依赖 `claude-agent-sdk` 自带的二进制。

## 快速开始

```bash
docker run -d \
  -p 8981:8981 \
  -e PASSWORD="yourpassword" \
  -v agents-data:/data \
  --tmpfs /tmp:rw,nosuid,nodev,size=2g,mode=1777 \
  <your-image>
```

需要注意的是, 如果 `/data` 不挂载, 存储的配置会丢失。

`--tmpfs /tmp:...` 让 `/tmp` 使用内存文件系统：容器停止/重启时自动清空，且 `size=2g` 限制其最大占用（详见下文“临时文件与 /tmp”）。不加也可以：`start.sh` 仍会在每次容器启动时清空 `/tmp`，只是运行期间没有体积上限。已有容器无法追加该挂载，需要删除后按上面的参数重建（`/data` 卷中的数据不受影响）。

如需本地构建并确保重新获取 Ubuntu 基础镜像和动态安装的最新依赖，请禁用构建缓存：

```bash
docker build --pull --no-cache -t agents-pod .
```

## 访问方式

| 方式 | 地址 |
|---|---|
| Web 终端 | `http://<host>:8981/ttyd/`（默认 `agent-default`）<br>`http://<host>:8981/ttyd/?arg=task1`（`agent-task1`）(HTTP Basic 认证, 用户 `admin`) |
| Omnigent Web UI | `http://<host>:8981/` (HTTP Basic 认证, 用户 `admin`) |
| 文件管理 | `http://<host>:8981/files/` (HTTP Basic 认证, 用户 `admin`) |
| 容器内 shell | `docker exec -it <container> bash` (默认 root) |

认证统一由 **nginx Basic Auth** 处理；ttyd、Omnigent、filebrowser 自身都不配置认证，并且只监听 `127.0.0.1`。filebrowser 以 `admin` 用户运行，上传到 `/data` 的文件属主是 `admin`，不再需要 `sudo chown`。旧的 `/omnigent/` 路径会重定向到根路径 `/`。

不再提供 SSH 接入。需要进入容器时直接 `docker exec` 开 shell 即可。

默认密码通过 `PASSWORD` 环境变量设置，未设置时为 `0raysnb`。

## 用户模型

- 终端会话默认落在非 root 的 `admin` 用户下 (zsh + oh-my-zsh)。
- `admin` 具有容器内免密 root：直接 `sudo -i` / `sudo <cmd>`。
- `admin` 本身密码锁定，登录靠 Web 认证与 docker exec，不再暴露 SSH。

## 多窗口与后台运行

ttyd 只是终端的一个“显示器”：真正的终端会话跑在容器内的 tmux server 里。页面刷新、关闭或网络波动只会杀掉 tmux 的 attach 客户端，tmux 会话中运行的 agent / 命令不会中断，重新打开页面即可继续。

tmux 会话按 URL 参数命名：

- 不带参数：`agent-default`
- `?arg=task1`：`agent-task1`（`?arg=` 的值为 `[A-Za-z0-9_-]` 组成的名字）
- `?arg=` 依赖 ttyd 的 `--url-arg`，参数名必须是 `arg`

每个连接执行 `tmux new-session -A -s agent-<name>`：会话已存在就 attach，不存在才创建。因此刷新页面、断线重连都不会新建会话，只会重新连回同一个 `agent-<name>`。

同一个名字在多个页面打开时会共享同一个 tmux 会话（也共享 current window）；需要互不干扰的页面请使用不同的 `?arg=` 名字。每个不同的名字会留下一个持久会话，刷新/重连不会新增；会话会一直保留到手动 `tmux kill-session -t agent-xxx`，`tmux ls` 可以查看所有会话，少量会话堆积是预期行为。

每次打开 Web 终端会弹出一个容器信息面板：hostname、uptime、CPU / 内存 / 磁盘占用、当前 tmux 会话列表。按任意键或 10 秒后关闭；也可以随时在终端里运行 `container-info` 手动查看。

## 临时文件与 /tmp

容器默认的 `/tmp` 位于可写层，`docker restart` 后仍会保留，AI agent / 构建产生的临时文件会持续堆积。推荐在运行时把它挂成 tmpfs（见“快速开始”）：

- tmpfs 随容器停止/重启自动清空（`docker restart` 即可，不需要重建容器）；
- `size=2g` 是硬上限，写满后进程收到 `ENOSPC`，不会撑爆宿主机磁盘。tmpfs 占用内存，且只在写入时实际占用；请根据可用内存调整大小。如果 agent 需要在 `/tmp` 放很大的构建产物，可以调大 `size`；不需要“重启清空”时可以去掉 `--tmpfs`，改用下面的兜底清理；
- 默认权限 `1777`，`admin` 可正常读写；没有加 `noexec`，避免 agent 在 `/tmp` 运行临时脚本时失败。

镜像内还有一层兜底，即使没有挂 tmpfs 也生效：

- `start.sh` 在每次容器启动时清空 `/tmp` 与 `/var/tmp`。容器运行期间不会自动清理 `/tmp`（避免误删 Claude / Omnigent 或长时间运行 agent 正在使用的临时文件）。

## 进程管理

容器以 **supervisord 作为 PID 1**，统一管理 nginx、filebrowser、ttyd 以及 Omnigent server/host：

- nginx / filebrowser / ttyd 崩溃后自动重启；Omnigent server/host 用 `startretries` 控制，避免配置错误时无限重启；启动顺序由 `priority` 控制；
- 在容器内用 `sudo supervisorctl status` 查看状态（`docker exec` 进入的 root shell 可省略 sudo），`sudo supervisorctl restart ttyd` 重启单个服务，`sudo supervisorctl tail -f nginx` 跟踪日志；
- 各服务日志位于 `/var/log/<name>.log` 和 `/var/log/<name>.err`，supervisord 自身日志为 `/var/log/supervisord.log`；
- 配置文件是 `conf/supervisord.conf`，构建时安装为 `/etc/supervisord.conf`；
- 容器收到 `docker stop` 的 SIGTERM 后，由 supervisord 按顺序停止各服务。

## tmux 配置

镜像内的 tmux 配置源文件是 `conf/tmux.conf`，构建时安装为 `/etc/tmux.conf`，后续针对项目调整直接改这个文件即可。当前默认：

- `buffer-limit 1`：自动 paste buffer 最多保留 1 个；
- `set-clipboard external`：tmux 复制时通过 OSC 52 写入浏览器剪贴板，同时不允许应用通过 OSC 52 创建 tmux buffer；
- copy mode 的鼠标 / 键盘复制绑定了 `-P`：复制内容不写入 tmux paste buffer，只写浏览器剪贴板。想恢复 tmux 内部 buffer（`prefix + ]`），删掉对应绑定里的 `-P` 即可。复制后粘贴请用浏览器 Ctrl+V / Shift+Insert，而不是 `prefix + ]`；
- 默认不启用 tmux 鼠标接管；需要通过 tmux 滚轮滚动或点击选择窗格时，取消 `set -g mouse on` 的注释。

在 Web 终端里也可以按住 Shift 拖选，使用 ttyd/xterm.js 自身的选中复制（完全不经过 tmux）。已有容器内修改配置后可用 `tmux source-file /etc/tmux.conf` 立即生效。

## 环境变量

| 变量 | 说明 |
|---|---|
| `PASSWORD` | nginx Basic Auth 密码（用户 `admin`，默认 `0raysnb`）；同时设置为容器 root 密码 |
| `PROXY` | HTTP/HTTPS 代理地址 (可选) |
| `PUBLIC_HOSTS` | 通过公网 HTTPS 访问 Omnigent 时的裸 `host[:port]`，多个值用逗号分隔；用于生成 `OMNIGENT_WS_ALLOWED_ORIGINS` |
| `OMNIGENT_WS_ALLOWED_ORIGINS` | 直接指定 Omnigent WebSocket 允许的 origin（可选；设置后优先于 `PUBLIC_HOSTS`） |

不再支持通过环境变量注入 API 配置（`OPENAI_API_KEY` / `OPENAI_BASE_URL` 已移除）。provider / profile 的添加与切换完全交给 cc-switch-cli，配置持久化在 `/data` 下，挂载卷后不会丢失。

> **Omnigent Origin**：nginx 在转发到 Omnigent 时会把 `Origin` 重写为 loopback（`http://127.0.0.1:6767`），因此通过局域网 IP 或域名访问都不需要再设置 `OMNIGENT_WS_ALLOWED_ORIGINS`。`OMNIGENT_WS_ALLOWED_ORIGINS` / `PUBLIC_HOSTS` 仍保留，用于绕过 nginx 直连 Omnigent 或特殊反代场景。代价是 nginx Basic Auth 成为唯一的访问/CSRF 边界。

`PROXY` 会同时设置大小写形式的 HTTP/HTTPS 代理环境变量，并为 Git 配置代理。Claude Code 的遥测、错误上报与自动升级默认关闭（`DISABLE_TELEMETRY=1`、`DISABLE_ERROR_REPORTING=1`、`DISABLE_AUTOUPDATER=1`、`CLAUDE_CODE_ENABLE_TELEMETRY=0`），并全局设置 `CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1`。需要升级 Claude Code 时，用 uv 更新 Omnigent（见下文）。

## 目录结构

```
/data/                  # 持久化卷
├── workspace/          # 主工作目录
├── tools/              # 预置安全工具
├── .claude/            # Claude Code 配置持久化 (CLAUDE_CONFIG_DIR)
├── .cc-switch/         # cc-switch 配置持久化 (CC_SWITCH_CONFIG_DIR)
├── .omnigent/          # Omnigent 数据与用户配置 (OMNIGENT_DATA_DIR / OMNIGENT_CONFIG_HOME)
│   └── config.yaml     # 默认 harness: claude-native -> iclaude
├── .SYSTEM.md          # 全局系统提示词 (iclaude / Claude 使用)
└── custom.sh           # 用户自定义启动脚本（自动 source）
```

`.claude`、`.cc-switch`、`.omnigent` 均通过环境变量 + 家目录软链接（`~/.claude`、`~/.cc-switch`、`~/.omnigent` → `/data/` 下对应目录）指向 `/data` 下的持久化目录，挂载卷后配置不会丢失。首次挂载空的 `/data`（如 bind mount）时，`start.sh` 会自动补建目录与软链接；`/data/.omnigent/config.yaml` 不存在时会从 `/etc/omnigent-config.yaml` 复制一份。

## AI CLI

- `claude`：由 Omnigent 的依赖 `claude-agent-sdk` 自带（当前 SDK 0.2.190 内置 Claude Code 2.1.337），通过 `/usr/local/bin/claude` 暴露；不安装 npm 版 Claude Code，也不安装 Codex。
- `iclaude` = `claude --dangerously-skip-permissions --system-prompt-file /data/.SYSTEM.md`，放在 admin 的 `~/.local/bin` 下，跳过交互式权限提示并固定使用 `/data/.SYSTEM.md` 作为系统提示词，仅在可无人值守运行的环境中使用。
- `cc-switch`：构建时取 [cc-switch-cli](https://github.com/SaladDay/cc-switch-cli) 最新 release。provider / profile 的添加、导入与切换都通过它完成（终端里运行 `cc-switch` 进入 TUI，可一键导入），当前只管理 Claude provider，不再通过环境变量注入 API 配置。
- `omnigent` / `omni`：Omnigent 的 CLI，安装在 admin 的 `~/.local/bin`，同时软链到 `/usr/local/bin`。Web UI 通过 supervisord 启动。
- Omnigent New Chat 的默认工作目录：优先取浏览器本地记录的最近 workspace；没有记录时取 host 的 home。镜像把 `omnigent-host` 的 `HOME` 设为 `/data/workspace`，因此新的默认工作目录是 `/data/workspace`。Omnigent 配置/状态仍由 `OMNIGENT_CONFIG_HOME` / `OMNIGENT_DATA_DIR` 保存在 `/data/.omnigent`；`/data/workspace/.omnigent` 是指向它的隐藏 symlink，用于兼容按 `~/.omnigent` 查找的代码路径。浏览器里已缓存的 `/home/admin` recent 需要清掉或重新选择 `/data/workspace` 一次才会切换。

升级 Omnigent / bundled Claude CLI：

本镜像在 Dockerfile 里对两个包做了精确 pin：

```dockerfile
uv tool install --python 3.12 \
    --with 'claude-agent-sdk==0.2.190' \
    omnigent==0.24.0
```

因此 `uv tool upgrade omnigent` 会提示 `Nothing to upgrade`（uv 遵守精确 pin）。**推荐的可复现升级方式**：

1. 修改 Dockerfile 里的 `omnigent==...` / `claude-agent-sdk==...`；
2. 重新构建并打新 tag：
   ```bash
   docker build --pull --no-cache -t agents-pod:<version> .
   ```
3. 容器内验证 `claude --version` 和根路径 `/`。

容器内临时验证（重启容器后丢失，因为只有 `/data` 持久化）：

```bash
sudo runuser -u admin -- env HOME=/home/admin PATH=/usr/local/bin:/usr/bin:/bin \
  uv tool install --force --python 3.12 \
    --with 'claude-agent-sdk==<new>' 'omnigent==<new>'

sudo supervisorctl stop omnigent-host
sudo supervisorctl stop omnigent-server
sudo supervisorctl start omnigent-server
sudo supervisorctl start omnigent-host
```

`claude` 包装脚本会在运行时重新查找 bundled CLI，不需要重建 symlink。`DISABLE_AUTOUPDATER=1` 固定了 Claude CLI 的自动升级，升级只走 uv。

如果希望 `uv tool upgrade` 可用，可以把 Dockerfile 改成不带精确 pin（不推荐，构建不再可复现）：

```dockerfile
uv tool install --python 3.12 --with claude-agent-sdk omnigent
```

> `uv sync` 不适用于当前方式：它用于有 `pyproject.toml` / `uv.lock` 的项目环境，而这里用的是 `uv tool` 的独立 tool venv。

## 文件传输

Web 终端 (ttyd) 已开启 ZMODEM 与 trzsz 协议支持（启动参数 `-t enableZmodem=true -t enableTrzsz=true`），镜像预装：

- `rz` / `sz` (lrzsz)
- `trz` / `tsz` (trzsz, 默认安装)

## 预装环境

- Python 3 + pip（Requests、Beautiful Soup、Semgrep、pip-audit、trzsz、impacket、pwntools、dirsearch、pycryptodome）
- uv + Omnigent（`claude-agent-sdk` 内置 Claude Code CLI；不装 Node.js/npm、Codex 或 npm 版 Claude Code）
- Ubuntu 26.04
- Ubuntu 26.04 默认 OpenJDK + CFR 0.152
- Ubuntu 26.04 默认 PHP
- 网络 / 侦察：nmap、dig、whois、traceroute、tcpdump、lsof、socat、nc
- 红队辅助：openssh-client（隧道 / 横向）、sshpass、rlwrap、proxychains4
- Web 测试：nikto、gobuster、dirsearch、sqlmap（`/data/tools/sqlmap`，git clone 便于 `git pull` 更新）
- 二进制 / 调试：binutils（strings / objdump / readelf）、gdb、strace、ltrace、yara、binwalk
- 蓝队 / 取证：inotify-tools、exiftool、tcpdump
- 其他：sqlite3、xmllint、universal-ctags、zsh + oh-my-zsh、File Browser、ttyd (最新 release)、supervisor (supervisord / supervisorctl)、tmux、ripgrep、jq 等常用审计与终端工具

为减小镜像体积和构建时间，镜像不预装 Metasploit、Burp、hashcat、nuclei、Volatility 等大型框架或需要 GPU 的工具，需要时可自行安装。Omnigent / claude-agent-sdk 固定为 0.24.0 / 0.2.190，File Browser、ttyd、cc-switch 以及未固定版本的 Python 工具会在构建时安装当时的最新版本；supervisor 由 apt 安装，CFR 固定为 0.152。镜像默认不预装任何 Skills，也不预装 Node.js/npm、Codex 或 npm 版 Claude Code。
