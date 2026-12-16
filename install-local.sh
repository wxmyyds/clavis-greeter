#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd -- "$(dirname -- "$0")"
if [[ ${1:-} == --stage ]]; then
    dest=${2:?missing staging root}
    binary=${3:?missing compiled greeter}
    install -Dm755 "$binary" "$dest/usr/lib/clavis-greeter/clavis-greeter"
    install -Dm644 session/login.kdl "$dest/usr/lib/clavis-greeter/login.kdl"
    install -Dm755 session/clavis-greeter-session "$dest/usr/bin/clavis-greeter-session"
    install -Dm755 setup.sh "$dest/usr/bin/clavis-greeter-setup"
    ln -s ../lib/clavis-greeter/clavis-greeter "$dest/usr/bin/clavis-greeter"
    install -Dm644 session/clavis-greeter.conf "$dest/etc/clavis-greeter.conf"
    install -Dm644 -t "$dest/usr/share/licenses/clavis-greeter" LICENSE licenses/*
    exit 0
fi
# Use pacman ownership for local installs too; never compile as root.
if (( EUID == 0 )); then echo 'Run ./install-local.sh as a normal user' >&2; exit 1; fi
makepkg -sif
sudo /usr/bin/clavis-greeter-setup "${1:-$(id -un)}"
