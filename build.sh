#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")" && pwd -P)
out=${1:-$root/build}
mkdir -p "$out"
cd "$out"
qmake6 "$root/clavis-greeter.pro" "QMAKE_CXXFLAGS+=${CXXFLAGS:-}" "QMAKE_LFLAGS+=${LDFLAGS:-}"
make -j"${JOBS:-2}"
