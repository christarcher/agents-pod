#!/bin/bash

# ---- 1. 密码 (HTTP / ttyd 认证; root 密码供 docker exec 后 su 使用) ----
PASSWORD="${PASSWORD:-0raysnb}"
echo "root:${PASSWORD}" | chpasswd 2>/dev/null

# ---- 2. 基础环境变量 (目录指向与遥测开关, 与 provider 配置无关) ----
# provider / profile 的切换完全交给 cc-switch-cli 管理, 不再通过环境变量注入 API 配置
ENV_FILE="/etc/audit-env"
cat > "$ENV_FILE" << EOF
export LANG=zh_CN.UTF-8
export LC_ALL=zh_CN.UTF-8
export CODEX_HOME="/data/.codex"
export CLAUDE_CONFIG_DIR="/data/.claude"
export CC_SWITCH_CONFIG_DIR="/data/.cc-switch"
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

# ---- 3. 持久化目录 & 家目录链接 (兼容首次挂载空 /data 的情况) ----
mkdir -p /data/workspace /data/.codex /data/.claude /data/.cc-switch /data/tools
chown -R admin:admin /data/workspace /data/.codex /data/.claude /data/.cc-switch 2>/dev/null
ln -sfn /data/.codex    /home/admin/.codex
ln -sfn /data/.claude   /home/admin/.claude
ln -sfn /data/.cc-switch /home/admin/.cc-switch

# ---- 4. 用户自定义 ----
[ -f /data/custom.sh ] && source /data/custom.sh || echo "[!] custom.sh failed, continuing..."

# ---- 5. 启动服务 ----
export LANG=zh_CN.UTF-8
export LC_ALL=zh_CN.UTF-8

# HTTP端认证
echo "admin:$(openssl passwd -6 "$PASSWORD")" > /etc/nginx/.htpasswd

/usr/sbin/nginx && echo "[+] nginx started on :8981"

FB_DB="/data/.filebrowser.db"
if [ ! -f "$FB_DB" ]; then
    echo "[+] filebrowser: first run, initializing..."
    filebrowser config init -d "$FB_DB"
    filebrowser users add admin "${PASSWORD}-default" -d "$FB_DB" --perm.admin
    filebrowser config set -d "$FB_DB" --baseURL /files --root /data/ --auth.method=noauth
else
    echo "[+] filebrowser: using existing database"
fi

filebrowser -d "$FB_DB" &
echo "[+] filebrowser started on :8080/files/"

echo "[+] ttyd started on :7681 (user: admin)"
# 以 admin 用户运行 ttyd, 终端会话落在 admin 下 (sudo 免密可用 root)
exec runuser -u admin -- \
    env HOME=/home/admin USER=admin LOGNAME=admin SHELL=/usr/bin/zsh TERM=xterm-256color \
    ttyd --writable --url-arg -c "admin:${PASSWORD}" -t 'unicodeVersion=11' /tmux.sh
