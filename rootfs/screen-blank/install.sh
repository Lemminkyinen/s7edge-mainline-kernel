#!/bin/sh
# Install the AMOLED screen-blanking watcher on Nura / OpenRC and disable
# legacy msm-fb-refresher (unnecessary with simpledrm).

set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root (e.g. sudo sh $0)" >&2
    exit 1
fi

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

install -m 755 "$SCRIPT_DIR/fb-blank-watcher" /usr/local/bin/fb-blank-watcher
install -m 755 "$SCRIPT_DIR/screen-blank.initd" /etc/init.d/screen-blank

rc-update add screen-blank default

rc-service msm-fb-refresher stop 2>/dev/null || true
rc-update del msm-fb-refresher boot 2>/dev/null || true

rc-service screen-blank restart || rc-service screen-blank start
echo "screen-blank installed and running."
