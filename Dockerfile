FROM ubuntu:26.04

LABEL maintainer="int_barbituric"
LABEL description="Codex & Claude Code based code audit"

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    # 基础
    ca-certificates wget curl git tmux locales xxd nginx sudo openssl \
    # 网络 & 侦察
    nmap dnsutils whois traceroute tcpdump iproute2 lsof \
    net-tools netcat-openbsd socat openssh-client \
    # 红队辅助 (sshpass / rlwrap / proxychains)
    sshpass rlwrap proxychains4 \
    # Web 测试
    nikto gobuster \
    # 二进制 & 调试
    binutils gdb strace ltrace yara \
    # 蓝队 & 取证
    inotify-tools binwalk libimage-exiftool-perl \
    # 数据库 & 解析
    sqlite3 libxml2-utils \
    # 代码导航 & 杂项
    universal-ctags psmisc rsync \
    # 编辑器
    vim \
    # 搜索 & 文本
    ripgrep fd-find tree jq bat less file \
    # 压缩
    unzip p7zip-full xz-utils bzip2 tar zip \
    # Python
    python3 python3-pip \
    # Java
    default-jre-headless \
    # PHP
    php-cli php-curl php-xml php-mbstring \
    # Node.js
    nodejs npm \
    # Shell & 文件传输 (ttyd 内置 ZMODEM/trzsz 协议支持, 服务端需要 rz/sz 与 trz/tsz 命令)
    zsh lrzsz \
    && rm -rf /var/lib/apt/lists/*

# 3. 基础二进制 (tini 固定版本, filebrowser / ttyd / cc-switch 均取最新 release)
RUN curl -fsSL --retry 3 \
        "https://github.com/krallin/tini/releases/download/v0.19.0/tini-amd64" \
        -o /usr/bin/tini && \
    curl -fsSL --retry 3 \
        "https://github.com/filebrowser/filebrowser/releases/latest/download/linux-amd64-filebrowser.tar.gz" \
        -o /tmp/fb.tar.gz && \
    tar -xzf /tmp/fb.tar.gz -C /usr/bin filebrowser && \
    rm /tmp/fb.tar.gz && \
    curl -fsSL --retry 3 \
        "https://github.com/tsl0922/ttyd/releases/latest/download/ttyd.x86_64" \
        -o /usr/bin/ttyd && \
    curl -fsSL --retry 3 \
        "https://github.com/SaladDay/cc-switch-cli/releases/latest/download/cc-switch-cli-linux-x64-musl.tar.gz" \
        -o /tmp/ccs.tar.gz && \
    tar -xzf /tmp/ccs.tar.gz -C /usr/bin cc-switch && \
    rm /tmp/ccs.tar.gz && \
    chmod +x /usr/bin/tini /usr/bin/filebrowser /usr/bin/ttyd /usr/bin/cc-switch

RUN locale-gen zh_CN.UTF-8 && update-locale LANG=zh_CN.UTF-8

COPY scripts/nginx.conf /etc/nginx/nginx.conf
COPY conf/tmux.conf /etc/tmux.conf

# 4. Codex & Claude Code
RUN npm install --global @openai/codex@latest @anthropic-ai/claude-code@latest && \
    npm cache clean --force

# 5. Python 常用库 & 审计工具 (trzsz 提供 trz/tsz, 配合 ttyd 的 trzsz 传输支持)
RUN python3 -m pip install --break-system-packages --no-cache-dir \
    requests \
    beautifulsoup4 \
    semgrep \
    pip-audit \
    trzsz \
    impacket \
    pwntools \
    dirsearch \
    pycryptodome

# 6. admin 用户: 默认工作用户, 密码锁定, 容器内 sudo 免密 root
RUN useradd --create-home --shell /usr/bin/zsh admin && \
    passwd --lock admin > /dev/null && \
    usermod -aG sudo admin && \
    printf 'admin ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/admin && \
    chmod 440 /etc/sudoers.d/admin

# 7. zsh + oh-my-zsh + 插件
RUN git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git /home/admin/.oh-my-zsh && \
    git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions.git /home/admin/.oh-my-zsh/custom/plugins/zsh-autosuggestions && \
    git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting.git /home/admin/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting && \
    rm -rf /home/admin/.oh-my-zsh/.git \
            /home/admin/.oh-my-zsh/custom/plugins/zsh-autosuggestions/.git \
            /home/admin/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting/.git
COPY conf/zshrc /home/admin/.zshrc

# 8. iclaude / icodex: bypass 权限提示的包装命令
RUN install -d -o admin -g admin -m 755 /home/admin/.local/bin && \
    printf '#!/usr/bin/env bash\n# claude with permission prompts disabled\nexec claude --dangerously-skip-permissions --system-prompt-file /data/.SYSTEM.md "$@"\n' \
        > /home/admin/.local/bin/iclaude && \
    printf '#!/usr/bin/env bash\n# codex with approvals & sandbox disabled\nexec codex --dangerously-bypass-approvals-and-sandbox -c "model_instructions_file=\\"/data/.SYSTEM.md\\"" "$@"\n' \
        > /home/admin/.local/bin/icodex && \
    chown admin:admin /home/admin/.local/bin/iclaude /home/admin/.local/bin/icodex && \
    chmod 755 /home/admin/.local/bin/iclaude /home/admin/.local/bin/icodex

# 9. 目录结构: 工具在 /data/tools, Codex/Claude/cc-switch 的配置全部持久化在 /data 下
RUN mkdir -p /data/workspace /data/.codex /data/.claude /data/.cc-switch /data/tools && \
    ln -sfn /data/.codex /home/admin/.codex && \
    ln -sfn /data/.claude /home/admin/.claude && \
    ln -sfn /data/.cc-switch /home/admin/.cc-switch && \
    git config --system user.name "christarcher" && \
    git config --system user.email "syq20190414@gmail.com" && \
    chown -R admin:admin /home/admin /data/workspace /data/.codex /data/.claude /data/.cc-switch

# 10. 复制审计工具 + sqlmap (git clone 便于持久化后 git pull 更新)
COPY tools/ /data/tools/
RUN git clone --depth=1 https://github.com/sqlmapproject/sqlmap.git /data/tools/sqlmap

# 11. 脚本 & 配置文件
COPY scripts/start.sh /start.sh
COPY scripts/tmux.sh /tmux.sh
COPY scripts/container-info.sh /usr/local/bin/container-info
COPY SYSTEM.md /data/.SYSTEM.md
RUN chmod +x /start.sh /tmux.sh /usr/local/bin/container-info && \
    chown admin:admin /data/.SYSTEM.md

# 12. .bashrc 注入 (zsh 为主 shell, bash 作为兜底)
RUN sed -i '1i\# Auto-attach tmux\nif [[ $- == *i* ]] && [ -z "${TMUX}" ]; then\n    exec /tmux.sh\nfi\n' /home/admin/.bashrc && \
    echo '[ -f /etc/audit-env ] && source /etc/audit-env' >> /home/admin/.bashrc && \
    echo '[ -f /data/custom.sh ] && source /data/custom.sh' >> /home/admin/.bashrc && \
    chown admin:admin /home/admin/.bashrc && \
    echo '[ -f /etc/audit-env ] && source /etc/audit-env' >> /root/.bashrc && \
    echo '[ -f /data/custom.sh ] && source /data/custom.sh' >> /root/.bashrc

# 13. 清理
RUN apt-get clean && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /home/admin/.cache; true

# 14. 写入history便于使用
RUN echo 'icodex' > /home/admin/.zsh_history && \
    echo 'icodex' > /home/admin/.bash_history && \
    chown admin:admin /home/admin/.zsh_history /home/admin/.bash_history

# 元数据
EXPOSE 8981
WORKDIR /data/workspace
VOLUME ["/data"]

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/start.sh"]
