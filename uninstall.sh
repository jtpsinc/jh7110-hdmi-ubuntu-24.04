#!/bin/bash
# Remove the HDMI kernel installed by install.sh. Ubuntu's own kernels are not touched.
#   sudo ./uninstall.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }
DIR=/boot/hdmi
KVER=$(cat "$DIR/version" 2>/dev/null || true)
if [ "$(uname -r)" = "$KVER" ] && [ -n "$KVER" ]; then
  echo "You are running the HDMI kernel ($KVER) right now. Boot Ubuntu's kernel first, then run this again."
  exit 1
fi
rm -f /etc/grub.d/42_jh7110_hdmi
rm -rf "$DIR"
[ -n "$KVER" ] && rm -rf "/lib/modules/$KVER" "/boot/config-$KVER"
grub-editenv /boot/grub/grubenv unset next_entry 2>/dev/null || true
update-grub
echo "UNINSTALL DONE"
