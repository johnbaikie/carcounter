#!/bin/sh
# Nightly OS update + reboot for the car counter (run by carcount-update.timer as root).
# Installed as /usr/local/sbin/carcount-nightly-update by scripts/install-nightly-update.sh -
# a root-owned copy, so nothing the carcount user can edit runs as root.
#
#   * Skips the night if the Pi is on battery (mains out): no updating or rebooting on battery.
#   * apt full-upgrade, keeping existing config files, never prompting.
#   * Reboots only if the upgrade succeeded; on failure leaves the Pi running.
#   * Writes /var/lib/carcount-update/last.json - the alerts service reads it to stay quiet
#     about the planned restart and to send a notification if the update failed.
#
#   carcount-nightly-update --dry-run   # show what would be upgraded, no changes, no reboot
set -u
STATE_DIR=/var/lib/carcount-update
STATE=$STATE_DIR/last.json
LOG=$STATE_DIR/last.log
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

mkdir -p "$STATE_DIR"
chmod 755 "$STATE_DIR"

state() {   # state <status> <reboot true|false> <upgraded count> <message>
    tmp=$STATE.tmp
    printf '{"time": %s, "status": "%s", "reboot": %s, "upgraded": %s, "message": "%s"}\n' \
        "$(date +%s)" "$1" "$2" "$3" "$(printf '%s' "$4" | tr -d '"\\' | tr '\n' ' ' | cut -c1-300)" > "$tmp"
    chmod 644 "$tmp"
    mv "$tmp" "$STATE"
}

if [ -r /run/carcount-ups.json ] && grep -q '"ac": false' /run/carcount-ups.json; then
    echo "On battery - skipping tonight's update and reboot."
    state skipped false 0 "On battery power - update and reboot skipped"
    exit 0
fi

export DEBIAN_FRONTEND=noninteractive
APT="apt-get -q -y -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"

{
    echo "=== $(date '+%F %T') nightly update ==="
    $APT update
} > "$LOG" 2>&1 || {
    echo "apt-get update failed - see $LOG"
    tail -n 20 "$LOG"
    state failed false 0 "apt-get update failed: $(tail -n 3 "$LOG")"
    exit 1
}

n=$(apt-get -s -o Debug::NoLocking=1 full-upgrade 2>/dev/null | grep -c '^Inst ')
echo "$n package(s) to upgrade."

if [ "$DRY" = 1 ]; then
    apt-get -s -o Debug::NoLocking=1 full-upgrade | grep '^Inst ' | cut -d' ' -f2-3
    echo "Dry run - nothing changed, no reboot."
    exit 0
fi

if ! $APT full-upgrade >> "$LOG" 2>&1; then
    echo "apt-get full-upgrade failed - not rebooting. See $LOG"
    tail -n 20 "$LOG"
    state failed false "$n" "apt-get full-upgrade failed (Pi left running, not rebooted): $(tail -n 3 "$LOG")"
    exit 1
fi
$APT autoremove >> "$LOG" 2>&1 || true
apt-get -q clean >> "$LOG" 2>&1 || true

echo "Upgraded $n package(s). Rebooting."
state ok true "$n" "Upgraded $n package(s), rebooting"
sync
systemctl reboot
