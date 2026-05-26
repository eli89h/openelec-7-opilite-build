#!/usr/bin/env bash
#
# fix-sources.sh
# --------------
# Applies every source-tree fix and stages every "dead host" package needed to
# build the OpenELEC H3 / opilite tree on a modern host (via the jessie Docker
# image). Run this ONCE inside the container, from the build root (/build),
# BEFORE the first `make image`.
#
# Get the source on the HOST first (this fork's tree):
#   git clone -b openelec-7.0 --depth 1 \
#     https://github.com/jernejsk/OpenELEC-OPi2 OPENELEC-OPILITE
#
# Then build the environment and run this script inside it:
#   docker build -t openelec-build .
#   docker run -it --rm -v "$PWD/OPENELEC-OPILITE":/build openelec-build bash
#   cd /build
#   bash fix-sources.sh
#   PROJECT=H3 SYSTEM=opilite ARCH=arm make image 2>&1 | tee build.log
#
# The script is idempotent where practical and prints a clear banner for each
# step. v4l-utils is fetched automatically; if jessie's old TLS can't reach
# linuxtv.org, grab that one file from a modern terminal (see end of script).
#
set -u   # not -e: we want to continue past a sed that already matched nothing

BUILD_ROOT="$(pwd)"
SRC="$BUILD_ROOT/sources"
say() { printf '\n========== %s ==========\n' "$*"; }
warn(){ printf '\n!!!!!!!!!! %s !!!!!!!!!!\n' "$*"; }

# Stop git from interactively prompting for credentials on dead/missing repos;
# it will fail fast instead of hanging.
export GIT_TERMINAL_PROMPT=0

# Helper: write a ".url" stamp so scripts/get skips downloading a file that is
# already present. The stamp MUST equal the package's expanded PKG_URL.
#   stamp <pkgdir> <filename> <url>
stamp() {
  local d="$SRC/$1" f="$2" u="$3"
  mkdir -p "$d"
  printf '%s' "$u" > "$d/$f.url"
}

# ---------------------------------------------------------------------------
say "1. Dead OpenELEC mirror -> LibreELEC (https)"
# DISTRO_MIRROR + DISTRO_SRC host, plus packages that hardcode the old mirror.
grep -rl "sources.openelec.tv/mirror" distributions/ packages/ 2>/dev/null \
  | xargs -r sed -i 's|http://sources.openelec.tv/mirror|https://sources.libreelec.tv/mirror|g'
sed -i 's|http://sources.openelec.tv|https://sources.libreelec.tv|g' \
  distributions/OpenELEC/options

# ---------------------------------------------------------------------------
say "2. Drop USB dongle drivers we don't use (onboard RTL8189FTV is in-kernel)"
sed -i 's/ADDITIONAL_DRIVERS=.*/ADDITIONAL_DRIVERS=""/' distributions/OpenELEC/options
sed -i '/ADDITIONAL_DRIVERS+=" mt7601u"/d' projects/H3/options

# ---------------------------------------------------------------------------
say "3. Disable HFS tools (broken patch, Mac drives not needed)"
sed -i 's/HFSTOOLS="yes"/HFSTOOLS="no"/' distributions/OpenELEC/options

# ---------------------------------------------------------------------------
say "4. tz: point at the 2016j tag (default branch renamed master->main)"
TZMK="$(find packages -path '*/tz/package.mk' | head -1)"
[ -n "$TZMK" ] && sed -i 's|PKG_GIT_BRANCH="master"|PKG_GIT_BRANCH="2016j"|' "$TZMK"

# ---------------------------------------------------------------------------
say "5. fakeroot: 1.21 never existed upstream -> use 1.20.2 (.bz2)"
FRMK="$(find packages -path '*/fakeroot/package.mk' | head -1)"
if [ -n "$FRMK" ]; then
  sed -i 's|PKG_VERSION="1.21"|PKG_VERSION="1.20.2"|' "$FRMK"
  sed -i 's|\.orig\.tar\.gz|.orig.tar.bz2|' "$FRMK"
fi

# ---------------------------------------------------------------------------
say "6. libssh: snapshot .tar.bz2 is dead -> use .tar.gz snapshot"
LSMK="$(find packages -path '*/libssh/package.mk' | head -1)"
[ -n "$LSMK" ] && sed -i 's|\.tar\.bz2|.tar.gz|' "$LSMK"

# ---------------------------------------------------------------------------
say "7. lockdev: dead Alioth git -> Debian tarball, with plain-Makefile build"
LDMK="$(find packages -path '*/lockdev/package.mk' | head -1)"
if [ -n "$LDMK" ]; then
  sed -i \
    -e 's|PKG_VERSION=.*|PKG_VERSION="1.0.3"|' \
    -e '/PKG_GIT_URL=/d' \
    -e '/PKG_GIT_BRANCH=/d' \
    -e 's|PKG_AUTORECONF="yes"|PKG_AUTORECONF="no"|' \
    -e 's|PKG_SITE=.*|PKG_SITE="http://packages.debian.org/lockdev"|' \
    "$LDMK"
  # add PKG_URL after PKG_SITE if not already present
  grep -q 'PKG_URL=' "$LDMK" || sed -i \
    '/PKG_SITE=/a PKG_URL="http://archive.debian.org/debian/pool/main/l/lockdev/lockdev_1.0.3.orig.tar.gz"' \
    "$LDMK"
  # append explicit build steps if not already appended
  if ! grep -q 'lockdev has no configure script' "$LDMK"; then
    cat >> "$LDMK" <<'EOF'

configure_target() {
  : # lockdev has no configure script; plain Makefile only
}

make_target() {
  make CC="$CC" AR="$AR" ARFLAGS="rcs" CFLAGS="$CFLAGS -fPIC -DPIC" static
}

makeinstall_target() {
  mkdir -p $SYSROOT_PREFIX/usr/lib
    cp liblockdev.a $SYSROOT_PREFIX/usr/lib
  mkdir -p $SYSROOT_PREFIX/usr/include
    cp src/lockdev.h src/ttylock.h $SYSROOT_PREFIX/usr/include
}
EOF
  fi
fi

# ---------------------------------------------------------------------------
say "8. Download the source tarballs whose original hosts are dead"
# These all download fine from inside the container (modern-TLS hosts excepted;
# see the v4l-utils note at the end).

# zlib / bzip2 / unzip - small host utils (bzip.org redirected to HTML)
mkdir -p "$SRC/bzip2"  && wget -q -O "$SRC/bzip2/bzip2-1.0.6.tar.gz" \
  "https://sourceware.org/pub/bzip2/bzip2-1.0.6.tar.gz"
stamp bzip2 "bzip2-1.0.6.tar.gz" "http://www.bzip.org/1.0.6/bzip2-1.0.6.tar.gz"

mkdir -p "$SRC/unzip" && wget -q -O "$SRC/unzip/unzip60.tar.gz" \
  "https://downloads.sourceforge.net/infozip/unzip60.tar.gz"
stamp unzip "unzip60.tar.gz" \
  "http://ftp.uk.i-scream.org/sites/www.ibiblio.org/gentoo/distfiles/unzip60.tar.gz"

# fakeroot 1.20.2 (Ubuntu pool)
mkdir -p "$SRC/fakeroot" && wget -q -O "$SRC/fakeroot/fakeroot_1.20.2.orig.tar.bz2" \
  "http://archive.ubuntu.com/ubuntu/pool/main/f/fakeroot/fakeroot_1.20.2.orig.tar.bz2"
stamp fakeroot "fakeroot_1.20.2.orig.tar.bz2" \
  "http://ftp.debian.org/debian/pool/main/f/fakeroot/fakeroot_1.20.2.orig.tar.bz2"

# lockdev 1.0.3 (Debian archive)
mkdir -p "$SRC/lockdev" && wget -q -O "$SRC/lockdev/lockdev_1.0.3.orig.tar.gz" \
  "http://archive.debian.org/debian/pool/main/l/lockdev/lockdev_1.0.3.orig.tar.gz"
stamp lockdev "lockdev_1.0.3.orig.tar.gz" \
  "http://archive.debian.org/debian/pool/main/l/lockdev/lockdev_1.0.3.orig.tar.gz"

# libssh 0.7.3 (.tar.gz snapshot)
mkdir -p "$SRC/libssh" && wget -q -O "$SRC/libssh/libssh-0.7.3.tar.gz" \
  "https://git.libssh.org/projects/libssh.git/snapshot/libssh-0.7.3.tar.gz"
stamp libssh "libssh-0.7.3.tar.gz" \
  "https://git.libssh.org/projects/libssh.git/snapshot/libssh-0.7.3.tar.gz"

# v4l-utils 1.10.1 (linuxtv.org). NOTE: Debian jessie's own wget/gnutls is too
# old to complete this TLS handshake. If this download fails inside the
# container, fetch it from a MODERN terminal/host and drop it in
# sources/v4l-utils/ (the bind mount makes it visible here). Either way the
# stamp below is what lets the build use it.
mkdir -p "$SRC/v4l-utils" && wget -q -O "$SRC/v4l-utils/v4l-utils-1.10.1.tar.bz2" \
  "https://www.linuxtv.org/downloads/v4l-utils/v4l-utils-1.10.1.tar.bz2" \
  || warn "v4l-utils download failed in-container (old TLS); fetch on host into sources/v4l-utils/"
stamp v4l-utils "v4l-utils-1.10.1.tar.bz2" \
  "http://linuxtv.org/downloads/v4l-utils/v4l-utils-1.10.1.tar.bz2"

# ---------------------------------------------------------------------------
say "9. Reconstruct GPU + VPU snapshots from preserved GitHub mirrors"
# sunxi-mali (Mali-400 GLES) and cedarx (Allwinner VPU) were dead down.nu
# snapshots; El-SiD preserved the exact unpacked contents on GitHub. Repack
# each into the tarball name/layout the build expects.

reconstruct() {  # reconstruct <pkg> <topdir> <github-url> <stamp-url>
  local pkg="$1" top="$2" gh="$3" url="$4"
  rm -rf "/tmp/$top"
  git clone --depth 1 "$gh" "/tmp/$top"
  rm -rf "/tmp/$top/.git"
  ( cd /tmp && tar -cJf "$top.tar.xz" "$top" )
  mkdir -p "$SRC/$pkg"
  cp "/tmp/$top.tar.xz" "$SRC/$pkg/"
  stamp "$pkg" "$top.tar.xz" "$url"
}

reconstruct sunxi-mali "sunxi-mali-20160229" \
  "https://github.com/El-SiD/opengl-sunxi-mali-20160229.git" \
  "http://down.nu/packages/sunxi-mali-20160229.tar.xz"

reconstruct cedarx "cedarx-20150512" \
  "https://github.com/El-SiD/cedarx-20150512.git" \
  "http://down.nu/packages/cedarx-20150512.tar.xz"

# ---------------------------------------------------------------------------
say "DONE applying fixes"
cat <<'EOF'
If the in-container v4l-utils download failed (jessie's TLS can be too old for
linuxtv.org), fetch it from a modern terminal/host and place it at:
    OPENELEC-OPILITE/sources/v4l-utils/v4l-utils-1.10.1.tar.bz2
        wget https://www.linuxtv.org/downloads/v4l-utils/v4l-utils-1.10.1.tar.bz2
(expected md5: 936c9c58343840e91294e4dcec7dc05f)
The .url stamp for it has already been written by this script.

NOTE on make 4.2.1: if the host 'make' fails to link with undefined
references to __alloca / __stat, add these two lines to the TOP of
build.OpenELEC-H3.arm-7.0-devel/make-4.2.1/glob/glob.c:
    #define __alloca alloca
    #define __stat   stat
(On Debian jessie's older glibc this is usually NOT needed.)

Then build:
    PROJECT=H3 SYSTEM=opilite ARCH=arm make image 2>&1 | tee build.log
EOF
