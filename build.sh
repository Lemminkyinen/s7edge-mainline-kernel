#!/usr/bin/env bash
# Build mainline Linux 7.3 + S-Boot boot shim (+ optional boot.img) for
# Samsung Galaxy S7 edge (SM-G935F, hero2lte / Exynos 8890).
#
# Usage:
#   ./build.sh
#   ./build.sh --ramdisk path/to/initramfs.gz --dt path/to/dt-stock.img
#   DEV_RECOVERY=1 ./build.sh --ramdisk ... --dt ...
#
# Environment overrides:
#   CROSS_COMPILE   Cross toolchain prefix (default: aarch64-linux-gnu-)
#   JOBS            Parallel make jobs (default: nproc)
#   DEV_RECOVERY    Set to 1 so any reboot/crash falls back to TWRP (default: 0)
#   LINUX_DIR       Kernel source directory (default: ./linux)
#   BUILD_DIR       Out-of-tree kernel build dir (default: ./build)
#   OUT_DIR         Output artifacts dir (default: ./out)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=patches/BASE
source "$ROOT/patches/BASE"

CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
JOBS="${JOBS:-$(nproc)}"
DEV_RECOVERY="${DEV_RECOVERY:-0}"
LINUX_DIR="${LINUX_DIR:-$ROOT/linux}"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
OUT_DIR="${OUT_DIR:-$ROOT/out}"

RAMDISK=""
DT_IMG=""
SKIP_MODULES=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --ramdisk) RAMDISK="$2"; shift 2 ;;
        --dt) DT_IMG="$2"; shift 2 ;;
        --skip-modules) SKIP_MODULES=1; shift ;;
        -h|--help)
            sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

echo "==> Checking toolchain (${CROSS_COMPILE}gcc)"
command -v "${CROSS_COMPILE}gcc" >/dev/null || {
    echo "Error: ${CROSS_COMPILE}gcc not found. Set CROSS_COMPILE= or install an aarch64 toolchain." >&2
    exit 1
}

if [[ ! -d "$LINUX_DIR/.git" ]]; then
    echo "==> Cloning base kernel ($REPO @ $COMMIT)"
    git clone --depth 5 "$REPO" "$LINUX_DIR"
    git -C "$LINUX_DIR" checkout -q "$COMMIT"
    echo "==> Applying patch series ($(ls "$ROOT"/patches/0*.patch | wc -l) patches)"
    git -C "$LINUX_DIR" \
        -c user.name="s7edge-builder" \
        -c user.email="s7edge-builder@localhost" \
        -c commit.gpgsign=false \
        am "$ROOT"/patches/0*.patch
else
    echo "==> Using existing kernel tree at $LINUX_DIR"
fi

mkdir -p "$BUILD_DIR" "$OUT_DIR"

echo "==> Configuring kernel (defconfig + hero2lte.config + Nura fragments)"
make -C "$LINUX_DIR" O="$BUILD_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" defconfig
"$LINUX_DIR/scripts/kconfig/merge_config.sh" -m -O "$BUILD_DIR" \
    "$BUILD_DIR/.config" \
    "$LINUX_DIR/arch/arm64/configs/hero2lte.config" \
    "$ROOT/config/nura-m1.fragment" \
    "$ROOT/config/nura-wifi.fragment" \
    "$ROOT/config/nura-batt.fragment" \
    "$ROOT/config/nura-thermal.fragment" \
    "$ROOT/config/nura-misc.fragment" \
    "$ROOT/config/nura-slim.fragment" \
    "$ROOT/config/nura-tlbi.fragment"
make -C "$LINUX_DIR" O="$BUILD_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" olddefconfig

TARGETS=(Image exynos/exynos8890-hero2lte.dtb)
if [[ "$SKIP_MODULES" -eq 0 ]]; then
    TARGETS+=(modules)
fi

echo "==> Building ${TARGETS[*]} (-j$JOBS)"
make -C "$LINUX_DIR" O="$BUILD_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" "${TARGETS[@]}"

KVER="$(cat "$BUILD_DIR/include/config/kernel.release")"
echo "==> Kernel release: $KVER"

if [[ "$SKIP_MODULES" -eq 0 ]]; then
    MOD_DIR="$OUT_DIR/modules"
    rm -rf "$MOD_DIR"
    mkdir -p "$MOD_DIR"
    make -C "$LINUX_DIR" O="$BUILD_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" \
        INSTALL_MOD_PATH="$MOD_DIR" INSTALL_MOD_STRIP=1 modules_install
    tar -C "$MOD_DIR/lib/modules" -czf "$OUT_DIR/modules-${KVER}.tar.gz" "$KVER"
    echo "==> Packed modules: $OUT_DIR/modules-${KVER}.tar.gz"
fi

IMAGE="$BUILD_DIR/arch/arm64/boot/Image"
DTB="$BUILD_DIR/arch/arm64/boot/dts/exynos/exynos8890-hero2lte.dtb"

echo "==> Building Exynos 8890 boot shim (DEV_RECOVERY=$DEV_RECOVERY)"
make -C "$ROOT/shim" clean
make -C "$ROOT/shim" \
    CROSS_COMPILE="$CROSS_COMPILE" \
    IMAGE="$IMAGE" \
    DTB="$DTB" \
    DEV_RECOVERY="$DEV_RECOVERY"
cp "$ROOT/shim/shim.bin" "$OUT_DIR/shim.bin"

if [[ -n "$RAMDISK" && -n "$DT_IMG" ]]; then
    BOOT_IMG="$OUT_DIR/boot-${KVER}.img"
    echo "==> Packing Samsung boot image: $BOOT_IMG"
    python3 "$ROOT/tools/mkbootimg.py" \
        --kernel "$OUT_DIR/shim.bin" \
        --ramdisk "$RAMDISK" \
        --dt "$DT_IMG" \
        -o "$BOOT_IMG"
    sha256sum "$BOOT_IMG" > "$BOOT_IMG.sha256"
    cat "$BOOT_IMG.sha256"
else
    echo "==> Built shim.bin (pass --ramdisk and --dt to pack boot.img)"
fi

echo "==> Done! Outputs in $OUT_DIR"
sha256sum "$IMAGE" "$DTB" "$OUT_DIR/shim.bin"
