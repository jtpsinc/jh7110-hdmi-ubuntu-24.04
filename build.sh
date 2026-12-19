#!/bin/bash
# Build HDMI-enabled Linux kernel packages for the StarFive VisionFive 2 (JH7110) on Ubuntu 24.04.
# Runs on the board itself, as a normal user (no sudo). Takes about 7-8 hours on the JH7110.
# Output: linux-image-*.deb (and headers/libc-dev packages) in $WORK.
#
# Settings (environment variables):
#   TAG         kernel tag to build              (default v7.4-rc7)
#   WORK        build directory                  (default ~/jh7110-hdmi-build)
#   BASECONFIG  config to start from             (default: the newest Ubuntu /boot/config-*-generic)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TAG=${TAG:-v7.4-rc7}
WORK=${WORK:-$HOME/jh7110-hdmi-build}
BASECONFIG=${BASECONFIG:-$( (ls -v /boot/config-*-generic 2>/dev/null || true) | tail -n 1)}
BASECONFIG=${BASECONFIG:-/boot/config-$(uname -r)}

missing=""
for t in git make gcc bc bison flex dpkg-buildpackage pahole zstd lz4 openssl; do command -v "$t" >/dev/null || missing="$missing $t"; done
[ -f /usr/include/libelf.h ] || missing="$missing libelf-dev"
[ -f /usr/include/openssl/ssl.h ] || missing="$missing libssl-dev"
[ -z "$missing" ] || { echo "Missing build tools:$missing (see the README for the apt-get line)"; exit 1; }
[ -f "$BASECONFIG" ] || { echo "Base config $BASECONFIG not found"; exit 1; }

mkdir -p "$WORK"
cd "$WORK"
if [ ! -d linux/.git ]; then
  echo "== downloading Linux $TAG from kernel.org"
  git clone --depth 1 --branch "$TAG" https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git linux
fi
cd linux
# The branch is named after this project's patch set, so a source tree prepared by an older version
# of this script gets a fresh branch from $TAG instead of mixing old and new patches.
BRANCH=jh7110-hdmi-2
if ! git rev-parse -q --verify "refs/heads/$BRANCH" >/dev/null; then
  git checkout -q -b "$BRANCH" "$TAG"
  for m in "$HERE"/patches/*.mbx; do
    echo "== applying $(basename "$m")"
    git -c user.name=jh7110-hdmi -c user.email=jh7110-hdmi@localhost am -q "$m"
  done
fi

echo "== configuring ($BASECONFIG + config.sh)"
cp "$BASECONFIG" .config
"$HERE/config.sh" .config
make olddefconfig >/dev/null
PKGVER=$(make -s kernelversion | sed 's/-rc/~rc/')-2jh7110hdmi
echo "== building $(make -s LOCALVERSION= kernelrelease), started $(date)"
# KBUILD_BUILD_USER/HOST keep this machine's user and host name out of the kernel's version string
nice -n 5 make -j"$(nproc)" LOCALVERSION= KDEB_PKGVERSION="$PKGVER" DPKG_FLAGS=-d \
  KBUILD_BUILD_USER=jh7110-hdmi KBUILD_BUILD_HOST=build bindeb-pkg
echo "== finished $(date)"
ls -la "$WORK"/*.deb
