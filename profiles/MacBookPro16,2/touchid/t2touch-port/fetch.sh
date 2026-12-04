#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# MacBookPro16,2 - stage (and optionally build + install) the t2touch port for
# this machine: upstream macintog/t2touch at the pinned commit, the three local
# deltas this port needs, and the kernel modules built against the running
# T2 kernel's headers.
#
#   sudo touchid/t2touch-port/fetch.sh                 # stage, build, install
#   T2DIR=/tmp/t2test touchid/t2touch-port/fetch.sh --stage-only
#
# Reinstall on a fresh omageeko/MicroOS: the T2 kernel itself (§2.1 of the
# profile README) and kbuild/<uname -r>/ headers must already be in place.
set -euo pipefail

UPSTREAM=https://github.com/macintog/t2touch
PIN=5934b05
HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
T2DIR=${T2DIR:-/var/lib/omageeko/t2}
stage_only=0
case "${1:-}" in
  --stage-only) stage_only=1 ;;
  "") ;;
  *) echo "usage: $0 [--stage-only]" >&2; exit 2 ;;
esac

say() { printf '\n== %s\n' "$*"; }
die() { echo "omageeko-t2: $*" >&2; exit 1; }

if [[ $T2DIR == /var/lib/omageeko/t2 || $stage_only -eq 0 ]]; then
  [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run with sudo"
fi

mkdir -p "$T2DIR"

# --- 1. upstream checkout at the pin -----------------------------------------
if [[ ! -d $T2DIR/src/.git ]]; then
  say "cloning $UPSTREAM @ $PIN into $T2DIR/src"
  git clone --quiet "$UPSTREAM" "$T2DIR/src"
  git -C "$T2DIR/src" checkout --quiet "$PIN"
else
  say "reusing existing checkout $T2DIR/src ($(git -C "$T2DIR/src" rev-parse --short HEAD))"
fi

# --- 2. this port's local delta ----------------------------------------------
say "applying the port's local delta"
install -m 0755 "$HERE/overlay/omageeko-t2-sep-transport-load.sh" "$T2DIR/src/"
install -m 0755 "$HERE/overlay/omageeko-t2-sep-transport-unload.sh" "$T2DIR/src/"
if git -C "$T2DIR/src" apply --reverse --check "$HERE/overlay/src/t2-bridge-network-prepare.patch" 2>/dev/null; then
  echo "   bridge-network patch already applied"
else
  git -C "$T2DIR/src" apply "$HERE/overlay/src/t2-bridge-network-prepare.patch"
  echo "   bridge-network patch applied (python -> /usr/bin/python3)"
fi
install -m 0644 "$HERE/req-nolzfse.txt" "$T2DIR/req-nolzfse.txt"
# the installer is a small wrapper around the checkout; keep it with the port
install -m 0755 "$HERE/install.sh" "$T2DIR/omageeko-t2-install.sh"

if [[ $stage_only -eq 1 ]]; then
  say "staged only: $T2DIR/src + omageeko-t2-install.sh"
  exit 0
fi

# --- 3. kernel modules against the running T2 kernel -------------------------
release=$(uname -r)
KDIR=$T2DIR/kbuild/$release
[[ -d $KDIR ]] || die "no headers in $KDIR - extract the matching linux-t2-headers first (profile README §2.1)"
[[ $(uname -r) == *-t2 ]] || die "not running a T2 kernel ($release): see profile README §2.1"

say "building t2_sep_transport.ko and applesmc.ko for $release"
podman run --rm -v "$T2DIR:/t2:z" archlinux bash -c '
  set -e
  pacman -Sy --noconfirm --needed gcc make binutils xxhash pahole pam >/dev/null
  cd /t2/src/src && make KDIR=/t2/kbuild/'"$release"' all
  cd /t2/src/packaging/applesmc-t2touch &&
    make KERNELRELEASE='"$release"' KDIR=/t2/kbuild/'"$release"''

# --- 4. stage the userspace (idempotent) -------------------------------------
say "running the port installer (idempotent; keeps existing identity state)"
"$T2DIR/omageeko-t2-install.sh"

cat <<'NEXT'

Staged. Next, in this order (profile README §3.3-§3.5):
  1. reboot (a SEP-pinned transport cannot be reloaded)
  2. sudo systemctl start t2-sep-transport t2-native-first-run
  3. t2touch enroll              (as the desktop user, polkit grant + touches)
  4. sudo touchid/setup.sh       (lock screen PAM)
NEXT
