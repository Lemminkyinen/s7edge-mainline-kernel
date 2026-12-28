#!/usr/bin/env python3
"""Patch postmarketOS / Nura init_functions.sh to close the MAX77854 MUIC USB switch.

Mainline Linux does not yet have a driver for the MAX77854 MUIC at i2c 0x25 on
hsi2c_1 (13650000.i2c). Calling muic_usb() before setup_usb_network() routes
USB D+/D- to the AP so USB gadget networking (RNDIS/NCM) works reliably.
"""

from __future__ import annotations

import pathlib
import sys

MUIC_FUNC = """# MUIC USB switch (MAX77854, i2c addr 0x25 on Exynos 8890 13650000.i2c /
# hsi2c_1): point CONTROL1 (0x0c) = 0x09 (COMN1SW + COMP2SW to USB) and
# CONTROL2 (0x0d): LowPwr (bit 0) off, CPEn (bit 2) on, only when ID (0x00)
# reads 0xb5. Every failure is guarded so init never aborts.
muic_usb() {
\tbus=
\tfor a in /sys/bus/i2c/devices/i2c-*; do
\t\tcase $(readlink -f "$a" 2>/dev/null) in *13650000.i2c*) bus=${a##*-} ;; esac
\tdone
\t[ -n "$bus" ] || { echo "MUIC: no i2c bus for 13650000, left as S-Boot set it"; return 1; }
\tid=$(/usr/bin/i2c "$bus" 0x25 0x00 2>&1) || true
\tc1=$(/usr/bin/i2c "$bus" 0x25 0x0c 2>&1) || true
\tc2=$(/usr/bin/i2c "$bus" 0x25 0x0d 2>&1) || true
\techo "MUIC on i2c-$bus: id $id control1 $c1 control2 $c2"
\t[ "$id" = 0xb5 ] || { echo "MUIC: id is not 0xb5, left as S-Boot set it"; return 1; }
\tcase $c2 in
\t0x*) ;;
\t*) echo "MUIC: bad control2 read ($c2), left as-is"; return 1 ;;
\tesac
\t/usr/bin/i2c "$bus" 0x25 0x0d $(( (c2 & ~1) | 4 )) > /dev/null 2>&1 || true
\t/usr/bin/i2c "$bus" 0x25 0x0c 0x09 > /dev/null 2>&1 || true
\techo "MUIC: now control1 $(/usr/bin/i2c "$bus" 0x25 0x0c 2>/dev/null) control2 $(/usr/bin/i2c "$bus" 0x25 0x0d 2>/dev/null)"
\treturn 0
}

"""


def patch_init_functions(path: pathlib.Path) -> None:
    """Inject muic_usb() and invoke it inside setup_usb_network()."""
    src = path.read_text()
    if "muic_usb()" in src:
        print(f"{path}: already patched")
        return

    anchor_func = "\nsetup_usb_network() {"
    if src.count(anchor_func) != 1:
        raise RuntimeError(f"Expected 1 occurrence of setup_usb_network() in {path}")
    src = src.replace(anchor_func, "\n" + MUIC_FUNC + "setup_usb_network() {", 1)

    anchor_call = '\tinfo "Setup usb network"\n\t# Run all usb network setup functions (add more below!)'
    if src.count(anchor_call) != 1:
        raise RuntimeError(
            f"Expected 1 occurrence of setup_usb_network body anchor in {path}"
        )
    src = src.replace(
        anchor_call,
        '\tinfo "Setup usb network"\n'
        "\t# Switch the MAX77854 MUIC USB data lines to the AP; never aborts init\n"
        "\tmuic_usb || true\n"
        "\t# Run all usb network setup functions (add more below!)",
        1,
    )

    path.write_text(src)
    print(f"{path}: patched OK")


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(f"Usage: {argv[0]} <path/to/init_functions.sh>", file=sys.stderr)
        return 2
    patch_init_functions(pathlib.Path(argv[1]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
