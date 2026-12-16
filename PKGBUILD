# Maintainer: wxmyyds <wxmyyds@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-only
pkgname=clavis-greeter
pkgver=2.0.0
pkgrel=1
pkgdesc='Self-contained Qt Quick graphical greeter for greetd on niri'
arch=('x86_64')
url="https://github.com/wxmyyds/clavis-greeter"
license=('GPL-3.0-only' 'OFL-1.1' 'Apache-2.0')
# qt6-* come with makepkg -s; the rest are runtime executables and plugins.
depends=('qt6-base' 'qt6-declarative' 'qt6-imageformats' 'niri' 'greetd' 'oo7')
checkdepends=('python' 'bubblewrap' 'weston')
optdepends=('gcr: graphical fallback prompts for locked Secret Service keyrings')
provides=('greetd-greeter')
backup=('etc/clavis-greeter.conf' 'usr/lib/clavis-greeter/login.kdl')
options=('!debug')
source=()
sha256sums=()

# Building straight from a checkout is intentional: the build uses these
# scripts and assets in place instead of copying them into $srcdir.
_repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)

build() {
    "$_repo_dir/build.sh" "$srcdir/build"
}

check() {
    "$_repo_dir/tests/check.sh" "$srcdir/build/clavis-greeter"
}

package() {
    "$_repo_dir/install-local.sh" --stage "$pkgdir" "$srcdir/build/clavis-greeter"
}
