# Nura / OpenRC Runtime Fixes

> [!NOTE]
> With patches `0017`–`0024` applied, hardware AMOLED display sleep,
> `/sys/class/backlight/panel`, and `s2mps16-rtc` IRQs (`hwclock --hctosys`)
> work natively in the kernel. The scripts below are **only needed for older
> kernel builds** (prior to `0017`). On current builds, simply ensure legacy
> `msm-fb-refresher` is disabled (`sudo rc-service msm-fb-refresher stop &&
> sudo rc-update del msm-fb-refresher boot`).

Userspace fixes to apply on a Galaxy S7 edge (`hero2lte`) running Nura /
postmarketOS with earlier mainline 7.3 builds.

## 1. Boot-time service fixes (`openrc-fixes.sh`)

Run once on the phone as root:

```sh
sudo sh openrc-fixes.sh
```

What it fixes:

- **System clock (`hwclock`)**: the kernel already sets system time from
  `s2mps16-rtc` at boot (`CONFIG_RTC_HCTOSYS=y`). OpenRC's `hwclock --hctosys`
  waits on an RTC update interrupt that `s2mps16-rtc` does not currently fire
  and times out with a boot error. Setting `clock_hctosys="NO"` in
  `/etc/conf.d/hwclock` resolves the failure while keeping `--systz` and
  `--systohc` working.
- **Brightness restore (`backlight`)**: mainline does not yet expose
  `/sys/class/backlight`. Removing the `backlight` service from the `default`
  runlevel and clearing `/var/cache/rc/backlight` silences the startup error.

## 2. AMOLED screen-blanking hotfix (`screen-blank/install.sh`)

Mainline `simpledrm` updates `/sys/class/graphics/fb0/blank` when the console
blank timer fires (after 5 minutes idle), but `simpledrm`'s blank is a no-op on
the bootloader-configured DECON hardware — so the screen stays lit indefinitely.
Meanwhile, the legacy `msm-fb-refresher` service spins unnecessarily on
`FBIOPAN_DISPLAY`.

Run once on the phone as root:

```sh
sudo sh screen-blank/install.sh
```

What it does:

- Stops `msm-fb-refresher` and removes it from the `boot` runlevel.
- Installs [`screen-blank/fb-blank-watcher`](screen-blank/fb-blank-watcher) to
  `/usr/local/bin/fb-blank-watcher` and enables the OpenRC
  [`screen-blank`](screen-blank/screen-blank.initd) service in `default`.
- Whenever `/sys/class/graphics/fb0/blank` transitions to non-zero, it writes
  zeros to `/dev/fb0`. Because the S7 edge uses an AMOLED panel, all pixels turn
  completely black/off (saving power and preventing burn-in). On unblank (key
  press or `echo 0 > /sys/class/graphics/fb0/blank`), `fbcon` redraws the
  console normally.
