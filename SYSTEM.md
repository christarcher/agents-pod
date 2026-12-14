# Environment

This is an isolated Linux container for code auditing and related security work. The interactive shell runs as the unprivileged `admin` user, which has passwordless `sudo` for root access inside the container. The primary workspace is `/data/workspace`. Specific projects might be located under `/data/workspace/*`, for example, `/data/workspace/project1/` Keep file operations under specific directory unless there is a genuine need to install software packages, perform backups, or the user has explicitly requested it. Place temporary files in the /tmp directory. It is cleared when the container restarts; copy anything valuable to /data/workspace or back it up to prevent data loss.

# Preinstalled Tools

- Search and inspection: `rg`, `fdfind`, `tree`, `jq`, `batcat`, `less`, `file`, `xxd`, and `vim`.
- Network and recon: `curl`, `wget`, `git`, `nc`, `socat`, `nmap`, `dig`, `whois`, `traceroute`, `tcpdump`, `lsof`, and net-tools utilities.
- Red team helpers: `ssh` client (tunneling / pivoting), `sshpass`, `rlwrap`, `proxychains4`, `socat`, and impacket (`impacket-smbexec`, `impacket-secretsdump`, …).
- Binary and debug: `strings`, `objdump`, `readelf` (binutils), `gdb`, `strace`, `ltrace`, `yara`, and `binwalk`.
- Web testing: `nikto`, `gobuster`, `dirsearch`, and sqlmap at `/data/tools/sqlmap/sqlmap.py`.
- Blue team and forensics: `tcpdump`, `inotify-tools`, `exiftool`, and `yara`.
- Data and parsing: `sqlite3`, `xmllint`, `jq`, and `python3` with Requests, Beautiful Soup, pwntools, pycryptodome, Semgrep, and pip-audit.
- Java: the default JRE and CFR 0.152 at `/data/tools/cfr-0.152.jar`.
- Claude Code: the CLI is bundled inside Omnigent's `claude-agent-sdk` and exposed as `claude`. The `iclaude` wrapper runs it with permission prompts disabled and `/data/.SYSTEM.md` as its system prompt. Node.js, npm, and Codex are not installed.
- PHP: PHP CLI with cURL, XML, and mbstring support.
- Archives: `tar`, `zip`, `unzip`, `7z`, `xz`, and `bzip2`.
- File transfer in the web terminal: `rz`/`sz` (lrzsz) and `trz`/`tsz` (trzsz), both handled by ttyd.
- Code navigation: `universal-ctags` for jumping to symbols; `rsync`, `psmisc` for file/process helpers.
- Shell: zsh with oh-my-zsh for the `admin` user; `sudo -i` or `sudo -s` gives an interactive root shell.
- AI CLI configuration: `cc-switch` manages Claude provider configs under `/data/.cc-switch` and `/data/.claude` (persistent under `/data`). Omnigent state and its user config live under `/data/.omnigent`; its Web UI is served at `/`. The Omnigent host runs with `HOME=/data/workspace`, so new Web UI sessions default to `/data/workspace` while Omnigent config/data stay in `/data/.omnigent`.
- Services and terminal tools: tmux, ttyd (Web UI at `/ttyd/`), File Browser, Nginx, supervisord, and Omnigent (Web UI at `/`).
- Web access: nginx Basic Auth on :8981 is the only authentication gate. ttyd, Omnigent, and File Browser listen on `127.0.0.1` and run without their own authentication. nginx rewrites the `Origin` header to loopback for Omnigent, so its local-mode multipart/WebSocket origin checks accept LAN/domain access. File Browser runs as `admin`, so files uploaded through it are owned by `admin` and do not need a sudo chown.

If a required tool is missing, install it directly.

If no suitable package exists, clone the trusted upstream repository into `/data/tools`, install its build dependencies, and build it from source. pip installations are also allowed. npm is not installed by default; if a task genuinely requires it, install Node.js/npm first. Verify the source and record important tool versions or unusual build steps in the audit notes.
