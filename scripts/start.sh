#!/bin/bash

# ---- 0. 清空临时目录 (仅容器启动时清理, 运行期间不动 /tmp) ----
# /tmp and /var/tmp live in the container's writable layer and would otherwise
# accumulate across restarts. When /tmp is mounted as tmpfs (recommended in
# README) it is already empty on every start and this is a harmless no-op.
find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true
find /var/tmp -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true

# ---- 1. 密码 (nginx Basic Auth; root 密码供 docker exec 后 su 使用) ----
PASSWORD="${PASSWORD:-0raysnb}"
export PASSWORD
echo "root:${PASSWORD}" | chpasswd 2>/dev/null

# ---- 2. 基础环境变量 (目录指向与遥测开关, 与 provider 配置无关) ----
# provider / profile 的切换完全交给 cc-switch-cli 管理, 不再通过环境变量注入 API 配置
#
# Omnigent 的 WebSocket origin 白名单：PUBLIC_HOSTS 是浏览器实际访问的
# 裸 host[:port]（例如 audit.example.com），多个值用逗号分隔。
OMNIGENT_WS_ALLOWED_ORIGINS="${OMNIGENT_WS_ALLOWED_ORIGINS:-}"
if [ -z "$OMNIGENT_WS_ALLOWED_ORIGINS" ] && [ -n "${PUBLIC_HOSTS:-}" ]; then
    OMNIGENT_WS_ALLOWED_ORIGINS="https://${PUBLIC_HOSTS//,/https://}"
fi
export OMNIGENT_WS_ALLOWED_ORIGINS

ENV_FILE="/etc/audit-env"
cat > "$ENV_FILE" << EOF
export LANG=zh_CN.UTF-8
export LC_ALL=zh_CN.UTF-8
export CLAUDE_CONFIG_DIR="/data/.claude"
export CC_SWITCH_CONFIG_DIR="/data/.cc-switch"
export OMNIGENT_DATA_DIR="/data/.omnigent"
export OMNIGENT_CONFIG_HOME="/data/.omnigent"
export OMNIGENT_AUTH_ENABLED=0
export OMNIGENT_WS_ALLOWED_ORIGINS="${OMNIGENT_WS_ALLOWED_ORIGINS}"
export DISABLE_AUTOUPDATER=1
export DISABLE_TELEMETRY=1
export DISABLE_ERROR_REPORTING=1
export CLAUDE_CODE_ENABLE_TELEMETRY=0
export CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1
EOF

# 代理（只在非空时写入）
if [ -n "${PROXY}" ]; then
    cat >> "$ENV_FILE" << EOF
export PROXY="${PROXY}"
export HTTP_PROXY="${PROXY}"
export HTTPS_PROXY="${PROXY}"
export http_proxy="${PROXY}"
export https_proxy="${PROXY}"
export NO_PROXY="${NO_PROXY:-localhost,127.0.0.1,172.16.0.0/12,10.0.0.0/8}"
export no_proxy="\${NO_PROXY}"
EOF
    git config --global http.proxy "${PROXY}" 2>/dev/null
fi

chmod 644 "$ENV_FILE"
# 让 start.sh、custom.sh 以及随后 exec 的 supervisord 继承这些变量
source "$ENV_FILE"

# ---- 3. 持久化目录 & 家目录链接 (兼容首次挂载空 /data 的情况) ----
mkdir -p /data/workspace /data/.claude /data/.cc-switch /data/.omnigent /data/tools
mkdir -p /data/.omnigent/.config /data/.omnigent/.cache /data/.omnigent/.local/share /data/.omnigent/.local/state
chown admin:admin /data
chown -R admin:admin /data/workspace /data/.claude /data/.cc-switch /data/.omnigent 2>/dev/null
ln -sfn /data/.claude    /home/admin/.claude
ln -sfn /data/.cc-switch /home/admin/.cc-switch
ln -sfn /data/.omnigent  /home/admin/.omnigent

# omnigent-host runs with HOME=/data/workspace (so the Web UI's default
# workspace is /data/workspace). Some Omnigent code paths still resolve
# ~/.omnigent directly, so keep that pointing at the real data dir.
if [ ! -e /data/workspace/.omnigent ] && [ ! -L /data/workspace/.omnigent ]; then
    ln -s /data/.omnigent /data/workspace/.omnigent
fi
chown -h admin:admin /data/workspace/.omnigent 2>/dev/null || true

# 首次启动灌入 Omnigent 用户配置；已有配置不覆盖
if [ ! -f /data/.omnigent/config.yaml ]; then
    cp /etc/omnigent-config.yaml /data/.omnigent/config.yaml
    chown admin:admin /data/.omnigent/config.yaml
fi

# /data 被 bind mount 覆盖时镜像里的 .SYSTEM.md 会消失；从 /etc 补一份。
# iclaude 以 admin 运行，必须保证文件可读。
if [ ! -f /data/.SYSTEM.md ]; then
    cp /etc/SYSTEM.md /data/.SYSTEM.md
fi
chown admin:admin /data/.SYSTEM.md
chmod 644 /data/.SYSTEM.md

# ---- 4. 用户自定义 ----
[ -f /data/custom.sh ] && source /data/custom.sh || echo "[!] custom.sh failed, continuing..."

# ---- 5. 启动服务 (supervisord 作为 PID 1 管理 nginx / filebrowser / ttyd / Omnigent) ----
export LANG=zh_CN.UTF-8
export LC_ALL=zh_CN.UTF-8

# HTTP端认证
echo "admin:$(openssl passwd -6 "$PASSWORD")" > /etc/nginx/.htpasswd

FB_DB="/data/.filebrowser.db"
if [ ! -f "$FB_DB" ]; then
    echo "[+] filebrowser: first run, initializing..."
    filebrowser config init -d "$FB_DB"
    # auth.method=noauth: this password is never used for login; the user only
    # exists to carry filebrowser's admin permissions.
    filebrowser users add admin "$(openssl rand -hex 16)" -d "$FB_DB" --perm.admin
else
    echo "[+] filebrowser: using existing database"
fi
# Enforce the nginx-only auth model on every start (idempotent).
filebrowser config set -d "$FB_DB" --baseURL /files --root /data/ --auth.method=noauth
# filebrowser runs as admin; make sure the DB and any SQLite WAL/journal files
# are writable by that user (uploads are then owned by admin, no sudo needed).
chown admin:admin /data/.filebrowser.db* 2>/dev/null || true

echo "[+] starting supervisord (nginx / filebrowser / ttyd / omnigent)"
export PASSWORD
exec /usr/bin/supervisord -c /etc/supervisord.conf
