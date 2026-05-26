# Building OpenELEC (H3 / opilite) for Orange Pi Lite — reproduction notes

This 2016-era OpenELEC fork won't build on a modern host: the toolchain is too
new for some bundled sources, and most of its download URLs are dead. The fix
is a two-part approach — an **era-correct Debian jessie container** for the
build environment, plus a **script that repairs the source tree and re-sources
every dead package**.

## Files

- `Dockerfile` — Debian jessie image with the exact host tools this tree needs.
- `fix-sources.sh` — run once inside the container; applies all source edits
  and downloads/reconstructs every dead-host package.

## Steps

1. Get the source tree (this fork) on your **host**

   ```bash
   git clone -b openelec-7.0 --depth 1 \
     https://github.com/jernejsk/OpenELEC-OPi2 OPENELEC-OPILITE
   ```

2. Put `Dockerfile` in the directory that now contains `OPENELEC-OPILITE`.
   Build the image and enter it with the source bind-mounted:

   ```bash
   docker build -t openelec-build .
   docker run -it --rm -v "$PWD/OPENELEC-OPILITE":/build openelec-build bash
   ```

3. Inside the container, from `/build`:

   ```bash
   cp /path/to/fix-sources.sh .   # or mount it in / paste it
   bash fix-sources.sh
   ```

   This applies all source edits and downloads/reconstructs every dead-host
   package, including v4l-utils. If the in-container v4l-utils download fails
   (jessie's TLS is old), fetch that one file from a modern terminal into
   `OPENELEC-OPILITE/sources/v4l-utils/` — the `.url` stamp is already written:

   ```bash
   wget https://www.linuxtv.org/downloads/v4l-utils/v4l-utils-1.10.1.tar.bz2
   ```

4. Build:

   ```bash
   PROJECT=H3 SYSTEM=opilite ARCH=arm make image 2>&1 | tee build.log
   ```

5. The flashable image lands in `OPENELEC-OPILITE/target/` (on your host, via
   the bind mount) as `OpenELEC-H3.arm-...-opilite.img.gz`.

## Why each fix exists

| Area | Problem | Fix |
|------|---------|-----|
| Build env | modern gcc/glibc breaks bundled make/glib etc. | Debian jessie container |
| Mirror | `sources.openelec.tv` is dead | repoint to `sources.libreelec.tv` (https) |
| make 4.2.1 | glob references `__alloca`/`__stat` on new glibc | `#define` them (rarely needed on jessie) |
| Dongle drivers | dead `down.nu` / mismatched repos, not needed | emptied `ADDITIONAL_DRIVERS` (onboard RTL8189FTV is in-kernel) |
| HFS tools | malformed patch | `HFSTOOLS="no"` |
| tz | default branch renamed master→main | pin tag `2016j` |
| fakeroot | 1.21 never existed upstream | use 1.20.2 (.bz2) |
| libssh | `.tar.bz2` snapshot gone | use `.tar.gz` snapshot |
| lockdev | Alioth git host dead; no autotools | Debian tarball + plain-Makefile build steps (`-fPIC`) |
| zlib/bzip2/unzip | dead/redirecting hosts | refetch from sourceware/sourceforge |
| sunxi-mali | dead `down.nu` snapshot (Mali-400 GLES) | reconstruct from El-SiD GitHub mirror |
| cedarx | dead `down.nu` snapshot (Allwinner VPU) | reconstruct from El-SiD GitHub mirror |
| v4l-utils | only on linuxtv (modern TLS) | auto-download; fall back to modern terminal if jessie TLS fails |

## The recurring "dead host" recipe

When the build dies with `Can't get <pkg> sources`, the pattern is always:

1. find a live copy of the exact file/version,
2. drop it in `sources/<pkg>/` with the **exact** filename `PKG_URL` expects,
3. create `sources/<pkg>/<file>.url` containing the package's `PKG_URL`
   (the build skips downloading when a matching `.url` stamp exists),
4. re-run.

For git packages, instead repoint `PKG_GIT_URL`/`PKG_GIT_BRANCH` to a live repo
(or switch to a release tarball, which is more stable).

## On-hardware checks after flashing

- **WiFi:** the onboard RTL8189FTV driver is compiled in (`CONFIG_RTL8189FS=m`),
  but may need a firmware blob / device-tree node to come up. Most likely thing
  to need attention on first boot.
- **Video:** confirm playback uses **CedarX hardware decode**, not software
  fallback.
