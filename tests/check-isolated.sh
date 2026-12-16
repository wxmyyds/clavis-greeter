#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Strict proof that the greeter needs no desktop-shell files or modules.
#
#   tests/check-isolated.sh <binary>
#   tests/check-isolated.sh --rebuild <binary>
#
# The second form rebuilds the checkout inside the same hidden view, proving the
# source tree does not reference the installed shell either.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
rebuild=0
if [[ ${1:-} == --rebuild ]]; then rebuild=1; shift; fi
bin=$(readlink -f "${1:?usage: check-isolated.sh [--rebuild] <binary>}")
command -v bwrap >/dev/null || { echo 'SKIP isolated test: bubblewrap unavailable'; exit 0; }

if strings "$bin" | grep -Eq '/etc/xdg/quickshell|qs/Modules/Lock'; then
    echo "FAIL: binary still references the desktop shell" >&2
    exit 1
fi
if ldd "$bin" | grep -Eq 'Clavis|Quickshell'; then
    echo "FAIL: binary links against the desktop shell" >&2
    exit 1
fi
echo "PASS binary has no desktop-shell strings or libraries"

args=(--dev-bind / / --tmpfs /tmp/greeter-isolated)
for path in /etc/xdg/quickshell /usr/lib/qt6/qml/Clavis /usr/lib/qt6/qml/Quickshell; do
    [[ -d $path ]] && args+=(--tmpfs "$path") && echo "hiding $path"
done
# The hidden directories still exist but are empty: a renamed/rebuilt shell.
bwrap "${args[@]}" --chdir /tmp/greeter-isolated -- bash -ec '
export XDG_RUNTIME_DIR=/tmp/greeter-isolated/runtime
mkdir -m 700 "$XDG_RUNTIME_DIR"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
if [[ "$1" == 1 ]]; then
    /home/WXM/Projects/clavis-greeter/build.sh /tmp/greeter-isolated/build
    test -x /tmp/greeter-isolated/build/clavis-greeter
    echo "PASS rebuilt inside hidden-shell view"
    /tmp/greeter-isolated/build/clavis-greeter --check /tmp/greeter-isolated/rebuilt.png
else
    "$2" --check /tmp/greeter-isolated/frame.png
fi
test "$(stat -c %s /tmp/greeter-isolated/*.png | sort -n | tail -1)" -gt 10000
echo "PASS isolated login frame"
' _ "$rebuild" "$bin"
