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
| Web 终端 | `http://<host>:8981` (HTTP Basic 认证, 用户 `admin`) |
| 文件管理 | `http://<host>:8981/files/` |
| 容器内 shell | `docker exec -it <container> bash` (默认 root) |

不再提供 SSH 接入。需要进入容器时直接 `docker exec` 开 shell 即可。

默认密码通过 `PASSWORD` 环境变量设置，未设置时为 `0raysnb`。

## 用户模型

- 终端会话默认落在非 root 的 `admin` 用户下 (zsh + oh-my-zsh)。
- `admin` 具有容器内免密 root：直接 `sudo -i` / `sudo <cmd>`。
- `admin` 本身密码锁定，登录靠 Web 认证与 docker exec，不再暴露 SSH。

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
