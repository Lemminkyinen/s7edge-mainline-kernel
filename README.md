# Mainline Linux 7.3 for Samsung Galaxy S7 edge (`hero2lte`)

Give an old **Samsung Galaxy S7 edge (Exynos 8890, `SM-G935F` / `hero2lte`)** a
second life running **mainline Linux 7.3** with a **Nura** (formerly
postmarketOS) userspace.

Instead of leaving a 2016 flagship with 8 cores, 4 GB RAM, UFS storage, 5 GHz
Wi-Fi, Bluetooth, and a built-in UPS battery in a drawer, this repository
packages the kernel patch series, Nura config fragments, S-Boot boot shim,
firmware initramfs tooling, and OpenRC userspace fixes needed to turn it into a
reliable headless Linux server or pocket tinker box.

> [!WARNING]
> **Back up your `EFS` and `BOOT` partitions in TWRP before flashing anything.**
> `EFS` contains your device-unique radio/IMEI calibration and cannot be
> regenerated. Keep a working TWRP recovery installed so you can always restore
> `BOOT` if an experiment fails to boot.

## Hardware status

Hardware-verified on an SM-G935F (`hero2lte`) running `7.3.0-nura-hero2lte-m1`:

| Subsystem | Status | Notes |
|---|---|---|
| CPU (8 cores) | Working | All 4× Mongoose M1 big + 4× Cortex-A53 cores online with M1 TLB/TTBR1 errata workarounds |
| GPU (Mali-T880) | Working | Mainline `panfrost` (`renderD128`), fixed 455 MHz clock |
| Wi-Fi (BCM4359) | Working | Exynos 8890 PCIe0 driver + `brcmfmac`, 2.4/5 GHz (firmware packed into initramfs) |
| Bluetooth (BCM4359C0) | Working | Exynos 8890 UART1 + `hci_bcm` serdev, `hci0` with `BCM4359C0.hcd` loaded |
| Battery & charger | Working | MAX77854 MFD/charger driver (writable current limits), mainline `max17042` fuel gauge, Exynos 8890 ADC |
| Display & screen sleep | Partial | `simpledrm` 60 Hz framebuffer; AMOLED screen-blanking OpenRC service powers pixels off on idle |
| Storage, USB, input | Working | UFS, microSD, buttons, touchscreen (`s6sa552`), USB gadget networking via MAX77854 MUIC switch |
| Swap | Working | `zram` with `zstd` compression |
| CPU/GPU DVFS & thermal | Not yet | Fixed bootloader/assigned clocks; Exynos 8890 APM/TMU drivers not ported yet |
| Native display / backlight | Not yet | No mainline DECON/DSI panel or `/sys/class/backlight` driver yet |
| RTC alarm IRQ / audio / modem / camera | Not yet | RTC timekeeping works at boot; wakealarm IRQ, audio, cellular, and cameras not implemented |

## Quick start

### 1. Prerequisites

On your build host you need `git`, `make`, `python3`, `bc`, `bison`, `flex`,
`dtc` (`fdtput`), `cpio`, `gzip`, `libssl-dev`, and an `aarch64` cross-compiler
(`aarch64-linux-gnu-gcc` or `aarch64-none-elf-gcc`).

On the phone, start from an unlocked Galaxy S7 edge (`hero2lte`) with TWRP and a
working Nura / postmarketOS rootfs installed. Pull a copy of your current
working `BOOT` partition (`dd if=/dev/disk/by-partlabel/BOOT of=stock-boot.img`)
and extract Samsung's DTBH header once:

```sh
./tools/extract-dtbh.py stock-boot.img dt-stock.img
```

### 2. Prepare firmware and initramfs

Broadcom Wi-Fi and Bluetooth firmware blobs are proprietary and are not included
here. See [`firmware/README.md`](firmware/README.md) for the exact filenames and
where to copy them from postmarketOS (`firmware-samsung-hero`) or stock Android.

Because `brcmfmac` is built into the kernel and probes before the rootfs is
mounted, pack the firmware and MAX77854 MUIC USB helper into your Nura
initramfs:

```sh
sudo ./firmware/pack-initramfs.sh \
    /path/to/nura-initramfs.gz \
    /path/to/your/brcm-firmware-dir \
    out/initramfs-wifi-bt.gz
```

Also copy the same `brcm/` files to `/lib/firmware/postmarketos/brcm/` (and
`/lib/firmware/brcm/`) on the phone's rootfs.

### 3. Build the kernel and boot image

```sh
./build.sh --ramdisk out/initramfs-wifi-bt.gz --dt dt-stock.img
```

For safer first-time testing, set `DEV_RECOVERY=1` — any reboot or crash will
automatically land in TWRP until you flash a normal (`DEV_RECOVERY=0`) build:

```sh
DEV_RECOVERY=1 ./build.sh --ramdisk out/initramfs-wifi-bt.gz --dt dt-stock.img
```

Outputs land in `out/`: `boot-7.3.0-nura-hero2lte-m1.img`,
`modules-7.3.0-nura-hero2lte-m1.tar.gz`, and `shim.bin`.

### 4. Flash safely over SSH

```sh
./tools/flash-usb.sh user@172.16.42.1 \
    out/boot-7.3.0-nura-hero2lte-m1.img \
    out/modules-7.3.0-nura-hero2lte-m1.tar.gz
```

The script installs `/lib/modules/7.3.0-nura-hero2lte-m1`, writes `BOOT`, and
verifies the SHA-256 readback before telling you to reboot.

### 5. Apply Nura / OpenRC runtime fixes

Once booted on mainline 7.3, apply the userspace fixes in [`rootfs/`](rootfs/):

- [`rootfs/openrc-fixes.sh`](rootfs/openrc-fixes.sh) — disables redundant
  `hwclock --hctosys` (the kernel already sets system time from `rtc0`) and
  removes stale `backlight` service state.
- [`rootfs/screen-blank/install.sh`](rootfs/screen-blank/install.sh) — stops
  legacy `msm-fb-refresher` and installs an OpenRC `screen-blank` watcher that
  zeros `/dev/fb0` when the console blanks so the AMOLED panel turns completely
  black on idle (preventing burn-in and saving power).

## Helpful tips

- **Charging current**: the charger driver defaults to a conservative `500 mA`
  USB input limit (`500000` µA). On a wall charger or high-power hub, raise it
  via sysfs:
  ```sh
  echo 1500000 | sudo tee /sys/class/power_supply/max77854-charger/input_current_limit
  ```
- **Screen wake**: press a hardware key or run
  `echo 0 | sudo tee /sys/class/graphics/fb0/blank` over SSH.
- **Avoid holding keys during boot**: holding Volume Up drops Nura's initramfs
  into the USB telnet debug shell.

## Credits

This work stands on the shoulders of the Exynos mainline and mobile Linux
communities:

- **[Nura / postmarketOS](https://postmarketos.org/)** — userspace, initramfs,
  firmware packaging, and kernel configuration foundation
- **[homecharlygit/samsung-hero2lte-mainline](https://github.com/homecharlygit/samsung-hero2lte-mainline)**
  and **[ztOS](https://github.com/homecharlygit/ztOS)** — mainline 7.3 hero2lte
  base tree (UFS, touchscreen, S2MPS16, 60 Hz DECON vclk, `simpledrm`)
- **Ivaylo Ivanov** — Exynos 8890 upstreaming work (clocks, PLLs, base DTS,
  S2MPS16 PMIC, USB DRD PHY)
- **[proshiv85-byte/dream2lte-mainline](https://github.com/proshiv85-byte/dream2lte-mainline)** —
  S-Boot boot shim, Samsung boot image tools, and Exynos 8895 driver references
- **Samsung downstream `herolte` 3.18 kernel** — register maps, pin states, and
  hardware calibration reference

## License

GPL-2.0-only (see [`LICENSE`](LICENSE)), matching the Linux kernel and upstream
components.
