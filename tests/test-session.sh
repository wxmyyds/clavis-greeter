#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Exercise the greetd wrapper's success/failure handoff with a fake niri.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
root=$(cd -- "$here/.." && pwd -P)
command -v bwrap >/dev/null && bwrap --dev-bind / / true 2>/dev/null || { echo 'SKIP session test: user namespaces unavailable'; exit 0; }
binary=$(readlink -f "${1:-$root/build/clavis-greeter}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/lib/clavis-greeter"
install -m644 "$root/session/login.kdl" "$tmp/lib/clavis-greeter/login.kdl"
install -m755 "$binary" "$tmp/lib/clavis-greeter/clavis-greeter"
printf 'CLAVIS_GREETER_USER=alice\n' > "$tmp/greeter.conf"

cat > "$tmp/niri" <<'EOF'
#!/bin/bash
[[ $1 == -c && -f $2 && $3 == -- && $4 == /* && $5 == --window ]] || { echo 'bad niri arguments' >&2; exit 2; }
if [[ ${NIRI_MODE:-} == success ]]; then
    touch "$XDG_RUNTIME_DIR/session.ok"
elif [[ ${NIRI_MODE:-} == crash ]]; then
    touch "$XDG_RUNTIME_DIR/window.exited"
    sleep 1
fi
exit 0
EOF
chmod +x "$tmp/niri"

run() {
    bwrap --dev-bind / / \
        --ro-bind "$tmp/niri" /usr/bin/niri \
        --ro-bind "$root/session/clavis-greeter-session" /usr/bin/clavis-greeter-session \
        --ro-bind "$tmp/greeter.conf" /etc/clavis-greeter.conf \
        --bind "$tmp/lib/clavis-greeter" /usr/lib/clavis-greeter \
        --tmpfs /tmp --chdir /tmp \
        env NIRI_MODE="$1" GREETD_SOCK=/tmp/none.sock /usr/bin/clavis-greeter-session \
        >"$tmp/out.log" 2>&1
}

if run success; then echo 'PASS session handoff exits 0'; else echo 'FAIL session handoff'; cat "$tmp/out.log"; exit 1; fi
if run crash; then echo 'FAIL crash was reported as success'; exit 1; else echo 'PASS crashed window returns failure'; fi
if grep -q 'window exited before session handoff' "$tmp/out.log"; then echo 'PASS failure log is explicit'; else cat "$tmp/out.log"; exit 1; fi
