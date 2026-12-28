#!/usr/bin/env bash
# Repack a Nura / postmarketOS initramfs with:
#   1. Static /usr/bin/i2c helper + MAX77854 MUIC USB switch patch in init_functions.sh
#   2. Broadcom BCM4359 Wi-Fi + BCM4359C0 Bluetooth firmware under /usr/lib/firmware/brcm/
#      and /usr/lib/firmware/postmarketos/brcm/
#
# Run as root (or under fakeroot) so initramfs file ownership/modes are preserved.
#
# Usage:
#   sudo ./firmware/pack-initramfs.sh <input-initramfs.gz> <brcm-fw-dir> <output-initramfs.gz>
#
# Where <brcm-fw-dir> contains:
#   brcmfmac4359c-pcie.bin  brcmfmac4359c-pcie.txt
#   brcmfmac4359-pcie.bin   brcmfmac4359-pcie.txt   (optional B1 fallback)
#   BCM4359C0.hcd                                    (optional, for Bluetooth)

set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "Usage: $0 <input-initramfs.gz> <brcm-fw-dir> <output-initramfs.gz>" >&2
    exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IN_INITRD="$(realpath "$1")"
FW_DIR="$(realpath "$2")"
OUT_INITRD="$3"
CROSS_CC="${CROSS_CC:-aarch64-linux-gnu-gcc}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> Extracting $IN_INITRD"
mkdir -p "$WORK/root"
(cd "$WORK/root" && gzip -dc "$IN_INITRD" | cpio -idmu --quiet)

echo "==> Building static aarch64 i2c helper"
"$CROSS_CC" -static -O2 -s -o "$WORK/root/usr/bin/i2c" "$ROOT/tools/i2c.c"
chmod 755 "$WORK/root/usr/bin/i2c"

if [[ -f "$WORK/root/init_functions.sh" ]]; then
    echo "==> Patching init_functions.sh for MAX77854 MUIC USB switch"
    python3 "$ROOT/initramfs/patch-init-functions.py" "$WORK/root/init_functions.sh"
fi

echo "==> Installing firmware from $FW_DIR"
mkdir -p "$WORK/root/usr/lib/firmware/brcm" "$WORK/root/usr/lib/firmware/postmarketos/brcm"
copied=0
for f in \
    brcmfmac4359c-pcie.bin brcmfmac4359c-pcie.txt \
    brcmfmac4359-pcie.bin brcmfmac4359-pcie.txt \
    BCM4359C0.hcd; do
    if [[ -f "$FW_DIR/$f" ]]; then
        install -m 644 "$FW_DIR/$f" "$WORK/root/usr/lib/firmware/brcm/$f"
        install -m 644 "$FW_DIR/$f" "$WORK/root/usr/lib/firmware/postmarketos/brcm/$f"
        copied=$((copied + 1))
    fi
done

if (( copied == 0 )); then
    echo "Error: no expected BCM4359 firmware files found in $FW_DIR" >&2
    exit 1
fi

echo "==> Repacking $OUT_INITRD ($copied firmware files copied)"
mkdir -p "$(dirname "$OUT_INITRD")"
(cd "$WORK/root" && find . -print0 | cpio --null -o -H newc --quiet | gzip -9) > "$OUT_INITRD"
ls -lh "$OUT_INITRD"
sha256sum "$OUT_INITRD"
