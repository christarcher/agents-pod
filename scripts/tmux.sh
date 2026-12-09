#!/bin/bash

# 已经在 tmux 里了，直接给 shell
if [ -n "${TMUX}" ]; then
    exec "${SHELL:-/bin/bash}" --login
fi

# ttyd --url-arg: /ttyd/?arg=task1 → $1=task1；无参数时使用 default
# 只接受安全字符，非法值回落到 default
NAME="${1:-default}"
case "${NAME}" in
    '' | *[!A-Za-z0-9_-]*)
        NAME="default"
        ;;
esac
SESSION="agent-${NAME}"

# -A: agent-<name> 已存在就 attach，不存在才创建；刷新/断线重连不会新建会话。
# 每次连接用 tmux popup 显示容器信息，按任意键或 10 秒后关闭。
exec tmux new-session -A -s "${SESSION}" -c /data/workspace \
    \; display-popup -E -w 90% -h 80% -T ' container info ' /usr/local/bin/container-info --wait
