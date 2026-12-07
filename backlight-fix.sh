#!/bin/bash
# Preserve display backlight brightness across hibernate/suspend on ASUS TUF
# laptops with nvidia_wmi_ec_backlight.
#
#   sudo ./backlight-fix.sh install    install and enable the systemd services
#   sudo ./backlight-fix.sh remove     disable and remove the services
#   ./backlight-fix.sh status          show service state and saved brightness

set -euo pipefail
DIR="$(dirname "$(readlink -f "$0")")"
BIN_DST=/usr/local/bin/display-backlight-sleep
SAVE_UNIT=/etc/systemd/system/display-backlight-save.service
RESTORE_UNIT=/etc/systemd/system/display-backlight-restore.service

need_root() { [[ $EUID -eq 0 ]] || { echo "Run with sudo"; exit 1; }; }

case "${1:-}" in
  install)
    need_root
    install -m 755 "$DIR/display-backlight-sleep" "$BIN_DST"
    install -m 644 "$DIR/display-backlight-save.service" "$SAVE_UNIT"
    install -m 644 "$DIR/display-backlight-restore.service" "$RESTORE_UNIT"
    systemctl daemon-reload
    systemctl enable display-backlight-save.service display-backlight-restore.service
    "$BIN_DST" save
    echo ">>> Installed and enabled. Run: $0 status"
    ;;
  remove)
    need_root
    systemctl disable display-backlight-save.service display-backlight-restore.service 2>/dev/null || true
    rm -f "$BIN_DST" "$SAVE_UNIT" "$RESTORE_UNIT"
    rm -rf /var/lib/display-backlight
    systemctl daemon-reload
    echo ">>> Removed."
    ;;
  status)
    echo "--- systemd units:"
    systemctl is-enabled display-backlight-save.service display-backlight-restore.service 2>&1 || true
    echo "--- saved state (/var/lib/display-backlight):"
    if [[ -d /var/lib/display-backlight ]]; then
      head -n 1 /var/lib/display-backlight/* 2>/dev/null || echo "empty"
    else
      echo "not created yet"
    fi
    echo "--- current backlight:"
    for dev in /sys/class/backlight/*; do
      [[ -d "$dev" ]] || continue
      echo "$(basename "$dev"): $(cat "$dev/brightness")/$(cat "$dev/max_brightness")"
    done
    ;;
  *)
    sed -n '2,8p' "$0"
    ;;
esac
