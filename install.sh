#!/bin/bash
# Install the HDMI kernel next to Ubuntu's own kernels, without making it the default.
#
#   sudo ./install.sh path/to/linux-image-<version>_<pkgversion>_riscv64.deb
#
# Everything goes into /boot/hdmi plus /lib/modules/<version>, with its own GRUB entry
# ("... (HDMI kernel)", id "jh7110-hdmi"). Ubuntu's kernels, their updates and the default
# boot entry are left alone. The next boot (and only the next one) uses the HDMI kernel.
# Undo with: sudo ./uninstall.sh
set -euo pipefail

DEB=${1:?usage: sudo $0 linux-image-<version>_<pkgversion>_riscv64.deb}
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }
[ -f "$DEB" ] || { echo "$DEB not found"; exit 1; }
PKG=$(dpkg-deb -f "$DEB" Package)
KVER=${PKG#linux-image-}
[ "$KVER" != "$PKG" ] || { echo "$DEB is not a linux-image package"; exit 1; }
case "$KVER" in *-dbg) echo "pick the linux-image package, not the -dbg one"; exit 1;; esac

DIR=/boot/hdmi
DTB=jh7110-starfive-visionfive-2-v1.3b.dtb
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "== unpacking $KVER"
dpkg-deb -x "$DEB" "$TMP"
MODSRC=""
for d in "$TMP/lib/modules/$KVER" "$TMP/usr/lib/modules/$KVER"; do [ -d "$d" ] && MODSRC=$d; done
[ -n "$MODSRC" ] || { echo "no modules found in the package"; exit 1; }
DTBSRC=$(find "$TMP" -name "$DTB" | head -n 1)
[ -n "$DTBSRC" ] || { echo "$DTB not found in the package"; exit 1; }

echo "== installing modules to /lib/modules/$KVER"
rm -rf "/lib/modules/$KVER"
cp -a "$MODSRC" /lib/modules/
depmod -a "$KVER"

echo "== installing kernel, device tree and initramfs to $DIR"
mkdir -p "$DIR"
cp "$TMP/boot/vmlinuz-$KVER" "$DIR/vmlinuz"
cp "$TMP/boot/config-$KVER" "$DIR/config"
cp "$TMP/boot/System.map-$KVER" "$DIR/System.map" 2>/dev/null || true
cp "$DTBSRC" "$DIR/$DTB"
echo "$KVER" > "$DIR/version"
# mkinitramfs reads /boot/config-<version> to check the initramfs compression is supported
cp "$TMP/boot/config-$KVER" "/boot/config-$KVER"
mkinitramfs -o "$DIR/initrd.img" "$KVER"

echo "== adding the GRUB entry"
cat > /etc/grub.d/42_jh7110_hdmi <<'EOF'
#!/bin/sh
# GRUB entry for the JH7110 HDMI kernel in /boot/hdmi (added by jh7110-hdmi-ubuntu install.sh)
set -e
D=/boot/hdmi
[ -f "$D/vmlinuz" ] && [ -f "$D/initrd.img" ] || exit 0
. /usr/share/grub/grub-mkconfig_lib
KVER=$(cat "$D/version" 2>/dev/null || echo unknown)
# Optional extra kernel options for this kernel only, e.g. video=HDMI-A-1:1920x1080@60
EXTRA=$(cat "$D/cmdline" 2>/dev/null || true)
P=$(make_system_path_relative_to_its_root "$D")
ROOTUUID=$(findmnt -n -o UUID /)
echo "Found HDMI kernel: $KVER" >&2
cat <<ENTRY
menuentry 'Ubuntu, with Linux $KVER (HDMI kernel)' --id jh7110-hdmi {
$(prepare_grub_to_access_device "$(grub-probe --target=device "$D")" | sed 's/^/	/')
	echo	'Loading Linux $KVER ...'
	linux	$P/vmlinuz root=UUID=$ROOTUUID ro $GRUB_CMDLINE_LINUX $GRUB_CMDLINE_LINUX_DEFAULT console=tty0 console=ttyS0,115200n8 $EXTRA
	echo	'Loading initial ramdisk ...'
	initrd	$P/initrd.img
	echo	'Loading device tree ...'
	devicetree	$P/jh7110-starfive-visionfive-2-v1.3b.dtb
}
ENTRY
EOF
chmod 755 /etc/grub.d/42_jh7110_hdmi
update-grub

echo "== the new GRUB entry"
awk '/--id jh7110-hdmi/,/^}/' /boot/grub/grub.cfg
grub-reboot jh7110-hdmi
echo
echo "Installed. The next boot (only) uses the HDMI kernel; after that, Ubuntu's kernel is the default again."
echo "To boot it: sudo poweroff, then unplug and replug the power (a warm reboot may not find the SD card)."
echo "INSTALL DONE"
