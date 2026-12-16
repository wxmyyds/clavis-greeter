#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Strict proof that the greeter needs no desktop-shell files or modules.
#
#   tests/check-isolated.sh [--rebuild] <binary>   # bubblewrap sandbox
#   tests/check-isolated.sh --no-sandbox [--rebuild] <binary>
#
# --rebuild rebuilds the checkout in the same hidden-shell view. --no-sandbox
# is for hosts without unprivileged user namespaces (e.g. CI containers); the
# caller must have hidden the shell paths already.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
repo=$(cd -- "$here/.." && pwd -P)
rebuild=0
sandbox=1
while [[ ${1:-} == --* ]]; do
    case $1 in
        --rebuild) rebuild=1 ;;
        --no-sandbox) sandbox=0 ;;
        *) break ;;
    esac
    shift
done
bin=$(readlink -f "${1:?usage: check-isolated.sh [--no-sandbox] [--rebuild] <binary>}")

if strings "$bin" | grep -Eq '/etc/xdg/quickshell|qs/Modules/Lock'; then
    echo "FAIL: binary still references the desktop shell" >&2
    exit 1
fi
if ldd "$bin" | grep -Eq 'Clavis|Quickshell'; then
    echo "FAIL: binary links against the desktop shell" >&2
    exit 1
fi
echo "PASS binary has no desktop-shell strings or libraries"

render() {
    local candidate=$1
    local out=$work/frame.png
    XDG_RUNTIME_DIR=$(mktemp -d) QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
        "$candidate" --check "$out"
    [[ $(stat -c %s "$out") -gt 10000 ]]
    echo "PASS isolated login frame: $out ($(stat -c %s "$out") bytes)"
}

if [[ $sandbox == 1 ]]; then
    if ! command -v bwrap >/dev/null || ! bwrap --dev-bind / / true 2>/dev/null; then
        echo "SKIP isolated sandbox: bubblewrap cannot create namespaces here"
        echo "     run with --no-sandbox after hiding the shell paths"
        exit 0
    fi
    args=(--dev-bind / / --tmpfs /tmp/greeter-isolated)
    for path in /etc/xdg/quickshell /usr/lib/qt6/qml/Clavis /usr/lib/qt6/qml/Quickshell; do
        [[ -d $path ]] && args+=(--tmpfs "$path") && echo "hiding $path"
    done
    bwrap "${args[@]}" --chdir /tmp/greeter-isolated -- bash -ec '
        export XDG_RUNTIME_DIR=/tmp/greeter-isolated/runtime
        mkdir -m 700 "$XDG_RUNTIME_DIR"
        export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
        if [[ $1 == 1 ]]; then
            "$2/build.sh" /tmp/greeter-isolated/build
            test -x /tmp/greeter-isolated/build/clavis-greeter
            echo "PASS rebuilt inside hidden-shell view"
            /tmp/greeter-isolated/build/clavis-greeter --check /tmp/greeter-isolated/rebuilt.png
        else
            "$3" --check /tmp/greeter-isolated/frame.png
        fi
        test "$(stat -c %s /tmp/greeter-isolated/*.png | sort -n | tail -1)" -gt 10000
        echo "PASS isolated login frame"
    ' _ "$rebuild" "$repo" "$bin"
    exit 0
fi

# --no-sandbox: trust the caller that the shell paths are hidden.
for path in /etc/xdg/quickshell /usr/lib/qt6/qml/Clavis /usr/lib/qt6/qml/Quickshell; do
    [[ -d $path ]] && echo "note: $path is visible; the caller should hide it"
done
work=$(mktemp -d /tmp/greeter-isolated.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
if [[ $rebuild == 1 ]]; then
    "$repo/build.sh" "$work/build"
    test -x "$work/build/clavis-greeter"
    echo "PASS rebuilt in hidden-shell view"
    render "$work/build/clavis-greeter"
else
    render "$bin"
fi
