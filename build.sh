#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Build the Clavis Greeter shell tree.
#
# Strategy: reference Clavis' real QML modules and services via symlinks,
# including the unmodified lock screen. No upstream source files are copied.
# Only three services need replacing because they read the *logged-in* user's
# HOME, which the greeter user cannot see:
#
#   Services/SystemIdentityService.qml  -> account name = target user
#   Services/AvatarService.qml          -> avatar       = target user's photo
#   Services/WallpaperService.qml       -> wallpaper    = world-readable copy
#
# Reference the files deployed by the installed Clavis Shell package.
# CLAVIS_SHELL_DIR may override a nonstandard installation directory.
# Everything is assembled into ./src unless an output directory is given.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAVIS="${CLAVIS_SHELL_DIR:-/etc/xdg/quickshell/clavis}"
OUT="${1:-$HERE/src}"

if [ ! -d "$CLAVIS" ]; then
    echo "error: Clavis shell dir not found: $CLAVIS" >&2
    exit 1
fi
# Keep link targets absolute, including when the override is a relative path.
CLAVIS="$(cd "$CLAVIS" && pwd -P)"
if [ ! -d "$CLAVIS/Services" ] || [ ! -f "$CLAVIS/Modules/Lock/DefaultLock.qml" ]; then
    echo "error: not a Clavis shell tree: $CLAVIS" >&2
    exit 1
fi

echo "==> Rebuilding $OUT from $CLAVIS"
rm -rf "$OUT"
mkdir -p "$OUT"

# Symlink every top-level entry except shell.qml (ours) and Services (rebuilt).
for entry in "$CLAVIS"/*; do
    name="$(basename "$entry")"
    case "$name" in
        shell.qml|AppShell.qml|Services) continue ;;
    esac
    ln -s "$entry" "$OUT/$name"
done

# Keep upstream services live through per-entry links, replacing only the
# three greeter-specific services. Link QML, JS and supporting assets alike.
mkdir -p "$OUT/Services"
for entry in "$CLAVIS"/Services/*; do
    name="$(basename "$entry")"
    case "$name" in
        SystemIdentityService.qml|AvatarService.qml|WallpaperService.qml) continue ;;
    esac
    ln -s "$entry" "$OUT/Services/$name"
done

# Install the shims from ./overrides.
for shim in SystemIdentityService.qml AvatarService.qml WallpaperService.qml; do
    cp "$HERE/overrides/$shim" "$OUT/Services/$shim"
done

# Keep our entry point inside the assembled root for qs.* import resolution.
cp "$HERE/overrides/shell.qml" "$OUT/shell.qml"

echo "==> Done. Tree:"
ls -la "$OUT" | sed 's/^/    /'
echo "    Services/: $(ls "$OUT/Services" | wc -l) entries"
