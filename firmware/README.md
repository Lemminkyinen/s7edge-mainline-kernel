# Firmware for Galaxy S7 edge (hero2lte)

Broadcom Wi-Fi and Bluetooth firmware blobs are proprietary and are **not**
committed to this repository. Pull them from the postmarketOS/Nura
`firmware-samsung-hero` package or from your own stock Android image
(`/vendor/firmware` or `/system/etc/wifi`).

## Required files

Place these files under `brcm/` (both inside the initramfs at
`/usr/lib/firmware/brcm/` and in the rootfs at `/lib/firmware/brcm/` or
`/lib/firmware/postmarketos/brcm/`):

| Mainline filename | Source in Samsung / pmOS `firmware-samsung-hero` | Purpose |
|---|---|---|
| `brcm/brcmfmac4359c-pcie.bin` | `bcmdhd_sta.bin_c0` | BCM4359 rev C0 Wi-Fi firmware (used on most SM-G935F units) |
| `brcm/brcmfmac4359c-pcie.txt` | `nvram_net.txt_c0` | BCM4359 rev C0 Wi-Fi NVRAM |
| `brcm/brcmfmac4359-pcie.bin` | `bcmdhd_sta.bin_b1` | BCM4359 rev B1 Wi-Fi firmware fallback (chiprev < 0x200) |
| `brcm/brcmfmac4359-pcie.txt` | `nvram_net.txt_b1` | BCM4359 rev B1 Wi-Fi NVRAM fallback |
| `brcm/BCM4359C0.hcd` | `BCM4359C0_*.hcd` (from stock `/vendor/firmware`) | Bluetooth patch RAM (LMP subversion `0x6106`) |

If your unit uses a Murata or Wisol Wi-Fi module variant and the generic
`nvram_net.txt_c0` fails to associate, substitute `nvram_net.txt_murata_c0` or
`nvram_net.txt_wisol_c0`.

## Why Wi-Fi firmware must be in the initramfs

`brcmfmac` is built into the kernel (`CONFIG_BRCMFMAC=y`, required because
`CONFIG_BRCMFMAC_PCIE` is a bool) and probes ~0.8 s after boot, several seconds
before the root filesystem is mounted. Packing `brcm/` directly into the
initramfs ensures `brcmfmac` loads firmware immediately without timing out.

Use [`pack-initramfs.sh`](pack-initramfs.sh) to inject the firmware, the static
`i2c` helper, and the MAX77854 MUIC USB switch hook into an existing Nura /
postmarketOS initramfs.
