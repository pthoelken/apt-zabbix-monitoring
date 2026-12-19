#!/bin/sh
# shellcheck disable=SC2086 # $OPTS is split into separate arguments on purpose
# Prints all APT counters as one JSON object for the Zabbix item apt.status.
# On any apt error it prints the error (no JSON) and exits non-zero, so Zabbix marks
# the dependent items unsupported instead of storing a false 0.

export LC_ALL=C
# Count Ubuntu phased updates too; otherwise `apt list --upgradable` shows updates while we report 0.
# Unknown option on Debian is ignored by apt.
OPTS="-q -s -o APT::Get::Always-Include-Phased-Updates=true"

fail() { printf 'apt-status error: %s\n' "$1"; exit 1; }

upgrade=$(apt-get $OPTS upgrade 2>&1) || fail "$upgrade"
dist=$(apt-get $OPTS dist-upgrade 2>&1) || fail "$dist"
autoremove=$(apt-get $OPTS autoremove 2>&1) || fail "$autoremove"

security=$(printf '%s\n' "$upgrade" | grep -ci '^Inst .*security')
updates=$(printf '%s\n' "$upgrade" | grep '^Inst ' | grep -vic security)
dist_upgrade=$(printf '%s\n' "$dist" | grep '^Inst ' | grep -vic security)
removable=$(printf '%s\n' "$autoremove" | grep -c '^Remv ')

reboot=0
if [ -e /var/run/reboot-required ]; then
  reboot=$(sort -u /var/run/reboot-required.pkgs 2>/dev/null | wc -l)
  [ "$reboot" -gt 0 ] || reboot=1
fi

# Stamp is touched by APT::Update::Post-Invoke-Success (apt.conf.d/02periodic); lists dir is the fallback.
last_update=$(stat -c %Y /var/lib/apt/periodic/update-success-stamp /var/lib/apt/lists 2>/dev/null | head -n 1)
[ -n "$last_update" ] || fail "cannot determine age of package lists"
lists_age=$(( $(date +%s) - last_update ))

printf '{"security":%d,"updates":%d,"dist_upgrade":%d,"autoremove":%d,"reboot":%d,"lists_age":%d}\n' \
  "$security" "$updates" "$dist_upgrade" "$removable" "$reboot" "$lists_age"
