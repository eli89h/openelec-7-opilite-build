FROM debian:jessie

# Debian jessie is EOL. Repoint apt at the permanent archive and ignore the
# expired Release "Valid-Until" dates so apt-get update works.
RUN printf '%s\n' \
  'deb [trusted=yes] http://archive.debian.org/debian/ jessie main' \
  'deb [trusted=yes] http://archive.debian.org/debian-security/ jessie/updates main' \
  > /etc/apt/sources.list

RUN apt-get -o Acquire::Check-Valid-Until=false update

# Host tools needed to build this 2016-era OpenELEC H3/opilite tree.
#  - device-tree-compiler : u-boot dtc check
#  - bzip2 / openjdk-7-jre-headless : reported missing by scripts/checkdeps
# If a later build stage reports another missing host tool, add it here and
# rebuild the image (docker build -t openelec-build .).
RUN apt-get install -y \
    gcc g++ make git wget cpio unzip bzip2 \
    bc gawk gperf zip xz-utils \
    libncurses5-dev libssl-dev \
    texinfo xfonts-utils openjdk-7-jre-headless \
    patchutils python xsltproc device-tree-compiler \
    && rm -rf /var/lib/apt/lists/*

# The OpenELEC build scripts dislike running as root.
RUN useradd -m -s /bin/bash builder
USER builder
WORKDIR /build
