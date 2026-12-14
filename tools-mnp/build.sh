#!/bin/sh
# Baut BFGMiner und packt /opt/bfgminer als Tarball. Läuft auf Debian/Ubuntu (auch in Containern).
# Aufruf: tools-mnp/build.sh <Version> <Arch-Name> <Ausgabeverzeichnis>
set -eu
VERSION=$1; ARCH=$2; OUT=$3
export DEBIAN_FRONTEND=noninteractive
SUDO=""; [ "$(id -u)" = 0 ] || SUDO=sudo
$SUDO apt-get update
$SUDO apt-get install -y --no-install-recommends \
  build-essential autoconf automake libtool pkg-config git ca-certificates yasm \
  libcurl4-gnutls-dev libjansson-dev libudev-dev libusb-1.0-0-dev uthash-dev \
  libncurses-dev libevent-dev libmicrohttpd-dev libhidapi-dev
# Die Untermodule nutzen git://-URLs, die GitHub nicht mehr bedient.
git config --global url."https://github.com/".insteadOf git://github.com/
# git.ozlabs.org (ccan) does not answer from the runners any more. Take the GitHub mirror of the ccan author;
# the submodule commit is pinned by its hash, so the content is the same.
git config --global url."https://github.com/rustyrussell/ccan.git".insteadOf git://git.ozlabs.org/~ccan/ccan
# A silent server must not hold the job for an hour: abort after 10 minutes.
timeout 600 git submodule update --init --recursive
# Version aus dem Tag (ohne führendes v), damit "bfgminer --version" die Fork-Version zeigt
export BFG_VERSION="${VERSION#v}"
./autogen.sh
CFLAGS="-O2 -fcommon -Wno-error -Wno-deprecated-declarations" \
  ./configure --prefix=/opt/bfgminer --disable-opencl --without-sensors --enable-cpumining
# CPU-Mining ist immer einkompiliert, damit Test und Release dieselbe Datei sind. BFGMiner nutzt es nur auf ausdrücklichen
# Wunsch (-S cpu:auto); der MineNewPeon-Daemon reicht das nie weiter (Raspberry Pi und ähnliche Geräte halten die Dauerlast nicht aus).
grep -q '^#define USE_CPUMINING' config.h || { echo "FEHLER: CPU-Mining nicht einkompiliert"; exit 1; }
make -j"$(nproc)"
rm -rf /tmp/mnp-stage && make install DESTDIR=/tmp/mnp-stage
mkdir -p "$OUT"
tar -C /tmp/mnp-stage -czf "$OUT/bfgminer-${VERSION}-linux-${ARCH}.tar.gz" opt/bfgminer
LD_LIBRARY_PATH=/opt/bfgminer/lib /tmp/mnp-stage/opt/bfgminer/bin/bfgminer --version | head -1
