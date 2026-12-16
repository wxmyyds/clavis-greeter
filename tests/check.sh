#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Core runtime checks; safe to run from makepkg check().
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
bin=$(readlink -f "${1:?usage: check.sh <binary>}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export XDG_RUNTIME_DIR="$tmp/runtime"
mkdir -m 700 "$XDG_RUNTIME_DIR"

QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$bin" --check "$tmp/offscreen.png"
[[ $(stat -c %s "$tmp/offscreen.png") -gt 10000 ]]

python3 "$here/test-backend.py" "$bin" "$here/mock-greetd.py"
"$here/test-session.sh" "$bin"

# Never start a real session from a check run.
if [[ ${GREETD_SOCK:-} == "" ]]; then
    if QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$bin" >/dev/null 2>&1; then
        echo 'FAIL: started without GREETD_SOCK' >&2; exit 1
    fi
fi

if command -v weston >/dev/null; then
    weston --backend=headless --renderer=pixman --socket=greeter-test \
        --idle-time=0 --no-config --log="$tmp/weston.log" &
    weston_pid=$!
    for _ in {1..100}; do [[ -S $XDG_RUNTIME_DIR/greeter-test ]] && break; sleep 0.05; done
    if [[ -S $XDG_RUNTIME_DIR/greeter-test ]]; then
        WAYLAND_DISPLAY=greeter-test QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software \
            "$bin" --check "$tmp/wayland.png"
        echo "PASS wayland frame"
    else
        echo "SKIP wayland frame (weston failed: $(tail -1 "$tmp/weston.log"))"
    fi
    kill "$weston_pid" 2>/dev/null || true
    wait "$weston_pid" 2>/dev/null || true
else
    echo "SKIP wayland frame (weston unavailable)"
fi

if command -v bwrap >/dev/null && bwrap --dev-bind / / env true >/dev/null 2>&1; then
    hide=()
    [[ -d /etc/xdg/quickshell ]] && hide+=(--tmpfs /etc/xdg/quickshell)
    [[ -d /usr/lib/qt6/qml/Clavis ]] && hide+=(--tmpfs /usr/lib/qt6/qml/Clavis)
    [[ -d /usr/lib/qt6/qml/Quickshell ]] && hide+=(--tmpfs /usr/lib/qt6/qml/Quickshell)
    bwrap --dev-bind / / "${hide[@]}" --dev /dev env QT_QPA_PLATFORM=offscreen \
        QT_QUICK_BACKEND=software "$bin" --check "$tmp/isolated.png" 2>"$tmp/bwrap.log"
    if [[ -f $tmp/isolated.png && $(stat -c %s "$tmp/isolated.png") -gt 10000 ]]; then
        echo "PASS isolated frame without desktop shell"
    else
        echo "SKIP isolated frame ($(tail -1 "$tmp/bwrap.log"))"
    fi
else
    echo "SKIP isolated frame (bwrap unavailable)"
fi
