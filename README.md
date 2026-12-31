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
| CPU (8 cores + DVFS) | Working | All 4× Mongoose M1 big (728–1872 MHz) + 4× Cortex-A53 (442–1586 MHz) with `schedutil` (`rate_limit_us=10000` default), M1 TLB/TTBR1 errata + KPTI optimizations (`vmalle1` safe baseline, `rodata=noalias`, `psi=0`, `CMA=64 MiB`), `REGCACHE_FLAT_S` PMIC buck caching (`~6.6–7.3×` fewer I2C IRQs), and passive thermal cooling |
| GPU (Mali-T880 + DVFS) | Working | Mainline `panfrost` (`renderD128`), `simple_ondemand` devfreq 260–650 MHz @ 700–800 mV + passive thermal cooling |
| Thermal sensors | Working | Exynos 8890 TMU (4 SoC zones: `cpu-big`, `cpu-little`, `gpu`, `isp`) + ADC battery & charger thermistors (`hwmon1`–`hwmon7`) |
| Display, sleep & backlight | Working | `simpledrm` 60 Hz framebuffer with hardware MIPI DSI `DISPLAY_OFF`/`DISPLAY_ON` on blank/wake (Power/Volume keys wake immediately), `/sys/class/backlight/panel` S6E3HF4 AOR dimming, and boot VCLK preservation when already at 60 Hz |
| RTC & wakealarm | Working | `s2mps16-rtc` with fixed PMIC IRQ base & `gpa3-6` GPIO; `hwclock --hctosys` and `wakealarm` IRQs work natively |
| Wi-Fi (BCM4359) | Working | Exynos 8890 PCIe0 driver + hardened `brcmfmac` (DMA barriers, bounds checks, unconfigured flowring guard), 2.4/5 GHz (firmware packed into initramfs) |
| Bluetooth (BCM4359C0) | Working | Exynos 8890 UART1 + `hci_bcm` serdev, `hci0` with `BCM4359C0.hcd` loaded |
| Battery & charger | Working | MAX77854 MFD/charger driver (writable clamped current limits), mainline `max17042` fuel gauge, Exynos 8890 ADC |
| Storage, USB, input | Working | UFS, microSD, buttons, touchscreen (`s6sa552`, checked cmd writes), USB gadget networking via MAX77854 MUIC switch |
| Swap | Working | `zram` with `zstd` compression |
| Audio / modem / camera | Not yet | Speakers/mic, cellular modem, and cameras not implemented yet |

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

### 5. Optional Nura / OpenRC runtime cleanup

With the current patch series (`0017`–`0059`), hardware AMOLED display blank/wake,
`/sys/class/backlight/panel`, `s2mps16-rtc` IRQs (`hwclock --hctosys`),
`schedutil` `rate_limit_us=10000`, and `rodata=noalias` / `psi=0` /
`loglevel=5` / `log_buf_len=1M` / `CMA=64 MiB` all work natively in the kernel
— no userspace workarounds are needed for new builds.

If you are upgrading from an older postmarketOS/Nura image, make sure the
legacy `msm-fb-refresher` service is stopped and removed (`rc-update del
msm-fb-refresher boot`). The legacy scripts under [`rootfs/`](rootfs/) remain
available for older kernel builds.

## Helpful tips

- **Charging current**: the charger driver defaults to a conservative `500 mA`
  USB input limit (`500000` µA). On a wall charger or high-power hub, raise it
  via sysfs:
  ```sh
  echo 1500000 | sudo tee /sys/class/power_supply/max77854-charger/input_current_limit
  ```
- **Display sleep & backlight**: blanking the console puts the AMOLED panel
  into hardware `DISPLAY_OFF` (`0x28`); press the Power button (or Volume keys)
  or run `echo 0 | sudo tee /sys/class/graphics/fb0/blank` to wake it back up
  with `DISPLAY_ON` (`0x29`). Adjust panel brightness via
  `/sys/class/backlight/panel/brightness` (`0`–`2520`).
- **Diagnostics & cmdline**: the kernel boots with `loglevel=5 log_buf_len=1M rodata=noalias psi=0` (`CONFIG_CMA_SIZE_MBYTES=64`) and exposes an 8-entry lockless per-CPU ringbuf at `/proc/m1_tlb_conflicts` for M1 TLB-conflict telemetry.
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
