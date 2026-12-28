#!/usr/bin/env bash
# Safely install kernel modules and flash boot.img to a running Galaxy S7 edge
# over USB or Wi-Fi SSH, with SHA-256 readback verification before rebooting.
#
# Usage:
#   ./tools/flash-usb.sh <user@host> <boot.img> [modules.tar.gz]
#
# Example:
#   ./tools/flash-usb.sh user@172.16.42.1 out/boot-7.3.0-nura-hero2lte-m1.img \
#       out/modules-7.3.0-nura-hero2lte-m1.tar.gz

set -euo pipefail

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <user@host> <boot.img> [modules.tar.gz]" >&2
    exit 2
fi

TARGET="$1"
BOOT_IMG="$2"
MOD_TAR="${3:-}"

[[ -f "$BOOT_IMG" ]] || { echo "Error: $BOOT_IMG not found" >&2; exit 1; }
IMG_SIZE="$(stat -c %s "$BOOT_IMG")"
IMG_SHA="$(sha256sum "$BOOT_IMG" | awk '{print $1}')"
MAX_BOOT=$((40 * 1024 * 1024))

if (( IMG_SIZE > MAX_BOOT )); then
    echo "Error: $BOOT_IMG is $IMG_SIZE bytes (> 40 MiB BOOT partition limit)" >&2
    exit 1
fi

echo "==> Image: $BOOT_IMG ($IMG_SIZE bytes, sha256 $IMG_SHA)"

if [[ -n "$MOD_TAR" ]]; then
    [[ -f "$MOD_TAR" ]] || { echo "Error: $MOD_TAR not found" >&2; exit 1; }
    echo "==> Uploading and installing modules tarball ($MOD_TAR)"
    scp "$MOD_TAR" "$TARGET:/tmp/kernel-modules.tar.gz"
    ssh -t "$TARGET" '
        set -eu
        KVER=$(tar -tzf /tmp/kernel-modules.tar.gz | head -n 1 | cut -d/ -f1)
        echo "Installing /lib/modules/$KVER"
        sudo rm -rf "/lib/modules/$KVER"
        sudo tar -C /lib/modules -xzf /tmp/kernel-modules.tar.gz
        sudo depmod -a "$KVER" 2>/dev/null || true
        rm -f /tmp/kernel-modules.tar.gz
    '
fi

echo "==> Uploading boot image"
scp "$BOOT_IMG" "$TARGET:/tmp/new-boot.img"

echo "==> Flashing /dev/disk/by-partlabel/BOOT and verifying SHA-256 readback"
READBACK="$(ssh -t "$TARGET" "
    set -eu
    sudo dd if=/tmp/new-boot.img of=/dev/disk/by-partlabel/BOOT bs=4M conv=fsync status=none
    sudo sync
    sudo head -c $IMG_SIZE /dev/disk/by-partlabel/BOOT | sha256sum | awk '{print \$1}'
    rm -f /tmp/new-boot.img
" | tr -d '\r\n ')"

if [[ "$READBACK" != "$IMG_SHA" ]]; then
    echo "ERROR: SHA-256 mismatch! Expected $IMG_SHA, read back $READBACK" >&2
    echo "Do NOT reboot until BOOT is restored or re-flashed cleanly." >&2
    exit 1
fi

echo "==> Verified OK ($READBACK). You can now reboot the phone: ssh $TARGET sudo reboot"
