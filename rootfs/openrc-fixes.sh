#!/bin/sh
# Apply Nura / OpenRC runtime fixes for mainline Linux 7.3 on Galaxy S7 edge:
#   1. Disable redundant hwclock --hctosys (kernel CONFIG_RTC_HCTOSYS already
#      sets system time from s2mps16-rtc; UIE/alarm IRQ is not yet wired).
#   2. Remove stale backlight service/cache (no mainline panel backlight driver yet).

set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root (e.g. sudo sh $0)" >&2
    exit 1
fi

# 1. hwclock: avoid --hctosys RTC tick timeout
if [ -f /etc/conf.d/hwclock ]; then
    [ -f /etc/conf.d/hwclock.orig ] || cp -a /etc/conf.d/hwclock /etc/conf.d/hwclock.orig
    if grep -q '^clock_hctosys=' /etc/conf.d/hwclock; then
        sed -i 's/^clock_hctosys=.*/clock_hctosys="NO"/' /etc/conf.d/hwclock
    else
        printf '\nclock_hctosys="NO"\n' >> /etc/conf.d/hwclock
    fi
    echo "Updated /etc/conf.d/hwclock (clock_hctosys=\"NO\")"
fi

# 2. backlight: remove service and stale cache entries
if command -v rc-update >/dev/null 2>&1; then
    rc-update del backlight default 2>/dev/null || true
fi
rm -rf /var/cache/rc/backlight /run/openrc/backlight
echo "Cleaned up backlight service and cache"
