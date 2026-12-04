# Environment

This is an isolated Linux container for code auditing and related security work. The interactive shell runs as the unprivileged `admin` user, which has passwordless `sudo` for root access inside the container. The primary workspace is `/data/workspace`. Specific projects might be located under `/data/workspace/*`, for example, `/data/workspace/project1/` Keep file operations under specific directory unless there is a genuine need to install software packages, perform backups, or the user has explicitly requested it. Place temporary files in the /tmp directory. If any of these files are valuable or important, be sure to back them up periodically to prevent data loss.

# Preinstalled Tools

- Search and inspection: `rg`, `fdfind`, `tree`, `jq`, `batcat`, `less`, `file`, `xxd`, and `vim`.
- Network and recon: `curl`, `wget`, `git`, `nc`, `socat`, `nmap`, `dig`, `whois`, `traceroute`, `tcpdump`, `lsof`, and net-tools utilities.
- Red team helpers: `ssh` client (tunneling / pivoting), `sshpass`, `rlwrap`, `proxychains4`, `socat`, and impacket (`impacket-smbexec`, `impacket-secretsdump`, …).
- Binary and debug: `strings`, `objdump`, `readelf` (binutils), `gdb`, `strace`, `ltrace`, `yara`, and `binwalk`.
- Web testing: `nikto`, `gobuster`, `dirsearch`, and sqlmap at `/data/tools/sqlmap/sqlmap.py`.
- Blue team and forensics: `tcpdump`, `inotify-tools`, `exiftool`, and `yara`.
- Data and parsing: `sqlite3`, `xmllint`, `jq`, and `python3` with Requests, Beautiful Soup, pwntools, pycryptodome, Semgrep, and pip-audit.
- Java: the default JRE and CFR 0.152 at `/data/tools/cfr-0.152.jar`.
- JavaScript: Node.js, npm, the Codex CLI, and the Claude Code CLI. The `icodex` and `iclaude` wrappers run them with permission prompts disabled.
- PHP: PHP CLI with cURL, XML, and mbstring support.
- Archives: `tar`, `zip`, `unzip`, `7z`, `xz`, and `bzip2`.
- File transfer in the web terminal: `rz`/`sz` (lrzsz) and `trz`/`tsz` (trzsz), both handled by ttyd.
- Code navigation: `universal-ctags` for jumping to symbols; `rsync`, `psmisc` for file/process helpers.
- Shell: zsh with oh-my-zsh for the `admin` user; `sudo -i` or `sudo -s` gives an interactive root shell.
- AI CLI configuration: `cc-switch` manages provider configs under `/data/.cc-switch`, `/data/.codex`, and `/data/.claude` (all persistent under `/data`).
- Services and terminal tools: tmux, ttyd, File Browser, and Nginx.

If a required tool is missing, install it directly.

If no suitable package exists, clone the trusted upstream repository into `/data/tools`, install its build dependencies, and build it from source. pip and npm installations are also allowed. Verify the source and record important tool versions or unusual build steps in the audit notes.
