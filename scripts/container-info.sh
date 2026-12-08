#!/bin/bash
# 容器信息面板：hostname / uptime / CPU / 内存 / 磁盘 / tmux 会话
# 由 /tmux.sh 通过 tmux display-popup 调用；也可以手动执行：container-info

host="$(hostname 2>/dev/null || cat /proc/sys/kernel/hostname 2>/dev/null || echo unknown)"

if command -v uptime >/dev/null 2>&1; then
    uptime_human="$(uptime -p 2>/dev/null || uptime)"
else
    uptime_human="$(awk '{s = int($1); printf "up %dd %dh %dm", s / 86400, (s % 86400) / 3600, (s % 3600) / 60}' /proc/uptime)"
fi

cpus="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo '?')"
load="$(awk '{print $1 ", " $2 ", " $3}' /proc/loadavg 2>/dev/null || echo '?')"
if command -v vmstat >/dev/null 2>&1; then
    cpu="$(vmstat 1 2 2>/dev/null | awk 'END {printf "user %s%%, sys %s%%, idle %s%%", $13, $14, $15}')"
fi
[ -n "${cpu:-}" ] || cpu="unknown"

if command -v free >/dev/null 2>&1; then
    mem="$(free -h 2>/dev/null | awk '/^Mem:/ {printf "%s / %s used, %s available", $3, $2, $7}')"
else
    mem="$(awk '/MemTotal/ {t = $2} /MemAvailable/ {a = $2} END {printf "%dMiB / %dMiB used, %dMiB available", (t - a) / 1024, t / 1024, a / 1024}' /proc/meminfo)"
fi

disk_line() {
    df -h "$1" 2>/dev/null | awk 'NR == 2 {printf "%s available / %s total (%s used)", $4, $2, $5}'
}

sessions="$(tmux list-sessions -F '  #{session_name}  attached=#{session_attached}  windows=#{session_windows}  last=#{t:session_activity}' 2>/dev/null)"
[ -n "${sessions}" ] || sessions="  (none)"

cat <<EOF
================ Container Info ================
Host       : ${host}
Uptime     : ${uptime_human}
CPU        : ${cpu}
Load       : ${load}  (${cpus} CPUs)
Memory     : ${mem}
Disk /data : $(disk_line /data)
Disk /     : $(disk_line /)
Sessions   :
${sessions}
================================================
EOF

# display-popup -E 会在命令退出后关闭弹窗；等待按键或 10 秒超时
if [ "${1:-}" = "--wait" ]; then
    printf '\nPress any key to close (auto-close in 10s)...'
    IFS= read -rsn1 -t 10 || true
    printf '\n'
fi
