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
git submodule update --init --recursive
# Version aus dem Tag (ohne führendes v), damit "bfgminer --version" die Fork-Version zeigt
export BFG_VERSION="${VERSION#v}"
./autogen.sh
CFLAGS="-O2 -fcommon -Wno-error -Wno-deprecated-declarations" \
  ./configure --prefix=/opt/bfgminer --disable-opencl --without-sensors
# Release-Pakete dürfen kein CPU-Mining enthalten: Raspberry Pi und ähnliche Geräte halten die Dauerlast nicht aus.
if grep -q '^#define USE_CPUMINING' config.h; then echo "FEHLER: CPU-Mining ist einkompiliert"; exit 1; fi
make -j"$(nproc)"
rm -rf /tmp/mnp-stage && make install DESTDIR=/tmp/mnp-stage
mkdir -p "$OUT"
tar -C /tmp/mnp-stage -czf "$OUT/bfgminer-${VERSION}-linux-${ARCH}.tar.gz" opt/bfgminer
LD_LIBRARY_PATH=/opt/bfgminer/lib /tmp/mnp-stage/opt/bfgminer/bin/bfgminer --version | head -1
