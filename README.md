# Codex & Claude Code Auditor (Web)

基于 [Codex](https://github.com/openai/codex) 与 [Claude Code](https://docs.anthropic.com/en/docs/claude-code) 的代码审计 / CTF 工作站 Docker 镜像。

这是一个专用镜像, 目前打算给代码审计使用, 直接把源码通过 filebrowser 传上去以后, 启动 codex / claude, 描述项目结构等, 达到开箱即用的目的。

## 快速开始

```bash
docker run -d \
  -p 8981:8981 \
  -e PASSWORD="yourpassword" \
  -v codex-data:/data \
  <your-image>
```

需要注意的是, 如果 `/data` 不挂载, 存储的配置会丢失。

如需本地构建并确保重新获取 Ubuntu 基础镜像和动态安装的最新依赖，请禁用构建缓存：

```bash
docker build --pull --no-cache -t codex-auditor-web .
```

## 访问方式

| 方式 | 地址 |
|---|---|
| Web 终端 | `http://<host>:8981`（默认 `agent-default`）<br>`http://<host>:8981/?arg=task1`（`agent-task1`）(HTTP Basic 认证, 用户 `admin`) |
| 文件管理 | `http://<host>:8981/files/` |
| 容器内 shell | `docker exec -it <container> bash` (默认 root) |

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
| `PASSWORD` | Web 终端 / 文件管理的密码 (默认为 0raysnb) |
| `PROXY` | HTTP/HTTPS 代理地址 (可选) |

不再支持通过环境变量注入 API 配置（`OPENAI_API_KEY` / `OPENAI_BASE_URL` 已移除）。provider / profile 的添加与切换完全交给 cc-switch-cli，配置持久化在 `/data` 下，挂载卷后不会丢失。

`PROXY` 会同时设置大小写形式的 HTTP/HTTPS 代理环境变量，并为 Git 配置代理。Claude Code 的遥测与错误上报默认关闭（`DISABLE_TELEMETRY=1`、`DISABLE_ERROR_REPORTING=1`、`CLAUDE_CODE_ENABLE_TELEMETRY=0`），并全局设置 `CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1`。

## 目录结构

```
/data/                  # 持久化卷
├── workspace/          # 主工作目录
├── tools/              # 预置安全工具
├── .codex/             # Codex 配置持久化 (CODEX_HOME)
├── .claude/            # Claude Code 配置持久化 (CLAUDE_CONFIG_DIR)
├── .cc-switch/         # cc-switch 配置持久化 (CC_SWITCH_CONFIG_DIR)
└── custom.sh           # 用户自定义启动脚本（自动 source）
```

三者均通过环境变量 + 家目录软链接（`~/.codex`、`~/.claude`、`~/.cc-switch` → `/data/` 下对应目录）指向 `/data` 下的持久化目录，挂载卷后配置不会丢失。首次挂载空的 `/data`（如 bind mount）时，`start.sh` 会自动补建目录与软链接。

## AI CLI

- `codex` / `claude`：构建时安装当时的最新版本。
- `icodex` = `codex --dangerously-bypass-approvals-and-sandbox`，`iclaude` = `claude --dangerously-skip-permissions`，放在 admin 的 `~/.local/bin` 下，跳过交互式权限/审批提示，仅在可无人值守运行的环境中使用。
- `cc-switch`：构建时取 [cc-switch-cli](https://github.com/SaladDay/cc-switch-cli) 最新 release。所有 provider / profile 的添加、导入与切换都通过它完成（终端里运行 `cc-switch` 进入 TUI，可一键导入），不再通过环境变量注入 API 配置。

## 文件传输

Web 终端 (ttyd) 内置 ZMODEM 与 trzsz 协议支持，镜像预装：

- `rz` / `sz` (lrzsz)
- `trz` / `tsz` (trzsz, 默认安装)

## 预装环境

- Python 3 + pip（Requests、Beautiful Soup、Semgrep、pip-audit、trzsz、impacket、pwntools、dirsearch、pycryptodome）
- Node.js + npm + Codex CLI + Claude Code CLI
- Ubuntu 26.04
- Ubuntu 26.04 默认 OpenJDK + CFR 0.152
- Ubuntu 26.04 默认 PHP
- 网络 / 侦察：nmap、dig、whois、traceroute、tcpdump、lsof、socat、nc
- 红队辅助：openssh-client（隧道 / 横向）、sshpass、rlwrap、proxychains4
- Web 测试：nikto、gobuster、dirsearch、sqlmap（`/data/tools/sqlmap`，git clone 便于 `git pull` 更新）
- 二进制 / 调试：binutils（strings / objdump / readelf）、gdb、strace、ltrace、yara、binwalk
- 蓝队 / 取证：inotify-tools、exiftool、tcpdump
- 其他：sqlite3、xmllint、universal-ctags、zsh + oh-my-zsh、File Browser、ttyd (最新 release)、tmux、ripgrep、jq 等常用审计与终端工具

为减小镜像体积和构建时间，镜像不预装 Metasploit、Burp、hashcat、nuclei、Volatility 等大型框架或需要 GPU 的工具，需要时可自行安装。Codex CLI、Claude Code CLI、File Browser、ttyd、cc-switch 以及未固定版本的 Python 工具会在构建时安装当时的最新版本；Tini 固定为 0.19.0，CFR 固定为 0.152。镜像默认不预装任何 Skills。
