#!/bin/sh
# Install the nightly OS update + reboot (root-owned copy + systemd timer).
#     sudo sh scripts/install-nightly-update.sh          # install / update, enable the midnight timer
#     sudo carcount-nightly-update --dry-run             # see what tonight would upgrade
#     sudo systemctl disable --now carcount-update.timer # turn it off
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo sh $0" >&2; exit 1; }
SRC=$(cd "$(dirname "$0")/.." && pwd)
sh -n "$SRC/scripts/nightly-update.sh"
install -o root -g root -m 755 "$SRC/scripts/nightly-update.sh" /usr/local/sbin/carcount-nightly-update
install -o root -g root -m 644 "$SRC/systemd/carcount-update.service" /etc/systemd/system/carcount-update.service
install -o root -g root -m 644 "$SRC/systemd/carcount-update.timer" /etc/systemd/system/carcount-update.timer
systemctl daemon-reload
systemctl enable --now carcount-update.timer
systemctl list-timers carcount-update.timer --no-pager
