#!/bin/sh
# Baut BFGMiner auf Alpine Linux (musl) und packt /opt/bfgminer als Tarball.
# Läuft im Alpine-Container, auch für linux/arm/v6 (Raspberry Pi 1, Zero) unter QEMU.
# Aufruf: tools-mnp/build-alpine.sh <Version> <Arch-Name> <Ausgabeverzeichnis>
set -eu
VERSION=$1; ARCH=$2; OUT=$3
apk add --no-cache build-base autoconf automake libtool pkgconf git ca-certificates m4 gettext-dev binutils linux-headers \
  curl-dev jansson-dev eudev-dev libusb-dev uthash-dev ncurses-dev libevent-dev libmicrohttpd-dev hidapi-dev
# Die Untermodule nutzen git://-URLs, die GitHub nicht mehr bedient.
git config --global url."https://github.com/".insteadOf git://github.com/
# git.ozlabs.org (ccan) does not answer from the runners any more (neither git:// nor https). Take the GitHub
# mirror of the ccan author; the submodule commit is pinned by its hash, so the content is the same.
git config --global url."https://github.com/rustyrussell/ccan.git".insteadOf git://git.ozlabs.org/~ccan/ccan
git config --global --add safe.directory '*'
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
# Laufzeitpakete für das Image (apk-Namen)
echo "curl jansson eudev-libs libusb ncurses-libs libevent libmicrohttpd hidapi" > /tmp/mnp-stage/opt/bfgminer/RUNTIME-DEPS.apk
# Prüfung: bei armv6 darf keine Datei Befehle ab ARMv7 enthalten
if [ "$ARCH" = armv6 ]; then
  bad=0
  for f in $(find /tmp/mnp-stage/opt/bfgminer -type f \( -perm -u+x -o -name '*.so*' \)); do
    a=$(readelf -A "$f" 2>/dev/null | sed -n 's/.*Tag_CPU_arch: //p' | head -1)
    [ -z "$a" ] && continue
    echo "$a  $f"
    case "$a" in v6*|v5*|v4*) ;; *) bad=1 ;; esac
  done
  [ "$bad" = 0 ] || { echo "FEHLER: Datei nicht für ARMv6 gebaut"; exit 1; }
fi
mkdir -p "$OUT"
tar -C /tmp/mnp-stage -czf "$OUT/bfgminer-${VERSION}-alpine-${ARCH}.tar.gz" opt/bfgminer
# Probelauf (ohne Pipe, damit ein Fehler das Skript abbricht)
LD_LIBRARY_PATH=/tmp/mnp-stage/opt/bfgminer/lib /tmp/mnp-stage/opt/bfgminer/bin/bfgminer --version >/tmp/mnp-version.txt
head -1 /tmp/mnp-version.txt
