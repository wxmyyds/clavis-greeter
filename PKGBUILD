# Maintainer: wxmyyds <wxmyyds@users.noreply.github.com>
# SPDX-License-Identifier: GPL-3.0-only
pkgname=clavis-greeter
pkgver=2.0.0
pkgrel=1
pkgdesc='Self-contained Qt Quick graphical greeter for greetd on niri'
arch=('x86_64')
url="https://github.com/wxmyyds/clavis-greeter"
license=('GPL-3.0-only' 'OFL-1.1' 'Apache-2.0')
depends=('bash' 'glibc' 'gcc-libs' 'qt6-base' 'qt6-declarative' 'qt6-imageformats' 'niri' 'greetd' 'oo7')
makedepends=('qt6-base' 'qt6-declarative' 'qt6-imageformats')
checkdepends=('python' 'bubblewrap' 'weston')
optdepends=('gcr: graphical fallback prompts for locked Secret Service keyrings')
provides=('greetd-greeter')
backup=('etc/clavis-greeter.conf' 'usr/lib/clavis-greeter/login.kdl')
options=('!debug')
source=()
sha256sums=()

# Build directly from the repository checkout, with all generated files in srcdir.
build() {
    "$startdir/build.sh" "$srcdir/build"
}

check() {
    "$startdir/tests/check.sh" "$srcdir/build/clavis-greeter"
}

package() {
    "$startdir/install-local.sh" --stage "$pkgdir" "$srcdir/build/clavis-greeter"
}
