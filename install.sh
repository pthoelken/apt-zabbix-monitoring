#!/usr/bin/env bash
# Purpose: Deploy apt/Zabbix config from a fixed repo on Debian.
# Output: ONLY colored log lines -> SUCCESS/ERROR | DATE | MESSAGE

set -o pipefail

# -------------------- Fixed configuration --------------------
REPO_URL="https://github.com/pthoelken/apt-zabbix-monitoring.git"   # <-- set your repo URL here
REPO_BRANCH="main"

DEST_ZBX_DIR="/etc/zabbix/zabbix_agent2.d"
DEST_APT_DIR="/etc/apt/apt.conf.d"

SRC_ZBX_REL="zabbix_agentd.d/apt-updates.conf"
SRC_APT_REL="apt.conf.d/02periodic"
SRC_SCRIPT_REL="scripts/apt-status.sh"
DEST_SCRIPT="/etc/zabbix/scripts/apt-status.sh"

# -------------------- Logging --------------------
ts() { date '+%Y-%m-%d %H:%M:%S'; }
ok() { echo -e "\e[32mSUCCESS\e[0m | $(ts) | $*"; }
err(){ echo -e "\e[31mERROR\e[0m   | $(ts) | $*" >&2; }
abort(){ err "$*"; exit 1; }

# -------------------- Pre-checks --------------------
[ "$EUID" -eq 0 ] || abort "Please run as root."
[ -n "$REPO_URL" ] || abort "REPO_URL is empty; set it inside the script."
command -v apt-get >/dev/null 2>&1 || abort "This script requires a Debian/apt-get system."

# Ensure destination directories exist
[ -d "$DEST_ZBX_DIR" ] || abort "Missing destination path: $DEST_ZBX_DIR"
[ -d "$DEST_APT_DIR" ] || abort "Missing destination path: $DEST_APT_DIR"
ok "Destination paths exist."

# -------------------- Ensure required packages --------------------
# git: clone this repo. Reboot flag (/var/run/reboot-required) for apt.reboot:
# Ubuntu ships it via update-notifier-common, Debian needs reboot-notifier.
REQUIRED_PKGS="git"
if grep -qiE '^(ID|ID_LIKE)=.*ubuntu' /etc/os-release 2>/dev/null; then
  REQUIRED_PKGS="$REQUIRED_PKGS update-notifier-common"
else
  REQUIRED_PKGS="$REQUIRED_PKGS reboot-notifier"
fi

MISSING_PKGS=""
for pkg in $REQUIRED_PKGS; do
  [ "$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null)" = "install ok installed" ] || MISSING_PKGS="$MISSING_PKGS $pkg"
done

if [ -n "$MISSING_PKGS" ]; then
  # No answer (e.g. no terminal) counts as "no".
  read -r -p "Required packages missing:$MISSING_PKGS. Install them now? [y/N] " answer || answer=""
  case "$answer" in
    [yYjJ]*) ;;
    *) abort "Required packages not installed:$MISSING_PKGS. Aborting." ;;
  esac
  DEBIAN_FRONTEND=noninteractive apt-get update -qq || abort "apt-get update failed."
  # shellcheck disable=SC2086 # one argument per package
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $MISSING_PKGS || abort "Installing$MISSING_PKGS failed."
  ok "Installed:$MISSING_PKGS"
else
  ok "Required packages present: $REQUIRED_PKGS"
fi

# -------------------- Clone to /tmp --------------------
TMP_DIR="$(mktemp -d -t repo-XXXXXX)" || abort "mktemp failed."
trap 'rm -rf "$TMP_DIR"' EXIT

REPO_DIR="$TMP_DIR/repo"
if git clone --depth=1 --branch "$REPO_BRANCH" "$REPO_URL" "$REPO_DIR" >/dev/null 2>&1; then
  ok "Repository cloned: $REPO_URL (branch: $REPO_BRANCH)"
else
  abort "Cloning repository failed: $REPO_URL (branch: $REPO_BRANCH)"
fi

# -------------------- Validate sources --------------------
SRC_ZBX="$REPO_DIR/$SRC_ZBX_REL"
SRC_APT="$REPO_DIR/$SRC_APT_REL"

[ -f "$SRC_ZBX" ] || abort "Source file missing in repo: $SRC_ZBX_REL"
[ -f "$SRC_APT" ] || abort "Source file missing in repo: $SRC_APT_REL"
[ -f "$REPO_DIR/$SRC_SCRIPT_REL" ] || abort "Source file missing in repo: $SRC_SCRIPT_REL"
ok "Source files found."

# -------------------- Install status script --------------------
if install -D -m 0755 "$REPO_DIR/$SRC_SCRIPT_REL" "$DEST_SCRIPT"; then
  ok "Copied: $SRC_SCRIPT_REL → $DEST_SCRIPT"
else
  abort "Copy failed: $SRC_SCRIPT_REL → $DEST_SCRIPT"
fi

# -------------------- Copy files --------------------
# Use 'install' for clean copy and permissions
if install -m 0644 "$SRC_ZBX" "$DEST_ZBX_DIR/apt-updates.conf"; then
  ok "Copied: $SRC_ZBX_REL → $DEST_ZBX_DIR/apt-updates.conf"
else
  abort "Copy failed: $SRC_ZBX_REL → $DEST_ZBX_DIR/apt-updates.conf"
fi

if install -m 0644 "$SRC_APT" "$DEST_APT_DIR/02periodic"; then
  ok "Copied: $SRC_APT_REL → $DEST_APT_DIR/02periodic"
else
  abort "Copy failed: $SRC_APT_REL → $DEST_APT_DIR/02periodic"
fi

# -------------------- Restart Zabbix Agent2 --------------------
if systemctl restart zabbix-agent2.service >/dev/null 2>&1; then
  sleep 1
  if systemctl is-active --quiet zabbix-agent2.service; then
    ok "Zabbix Agent2 restarted successfully."
  else
    abort "Zabbix Agent2 is not active after restart."
  fi
else
  abort "Restarting zabbix-agent2.service failed."
fi

# -------------------- Cleanup (trap removes /tmp) --------------------
ok "Temporary directory removed."
ok "Deployment finished."
