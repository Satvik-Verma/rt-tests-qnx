#!/bin/bash
# Build cyclictest and hackbench from rt-tests v2.11 for QNX SDP 8.0.
#   ./build-qnx.sh [x86_64] [aarch64le]      (default: both)
# Clones the pinned upstream release by URL, applies patches/*.patch and builds into out/<arch>/.
# Needs: git, and the QNX SDP 8.0 environment (source ~/qnx800/qnxsdp-env.sh, or set QNX_SDP_ENV).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
UPSTREAM_URL=https://git.kernel.org/pub/scm/utils/rt-tests/rt-tests.git
UPSTREAM_TAG=v2.11
SRC=$HERE/build/rt-tests
if [ -z "${QNX_HOST:-}" ]; then
  ENVF=${QNX_SDP_ENV:-$HOME/qnx800/qnxsdp-env.sh}
  [ -f "$ENVF" ] || { echo "QNX SDP 8.0 environment not found; source qnxsdp-env.sh or set QNX_SDP_ENV" >&2; exit 1; }
  source "$ENVF" >/dev/null
fi
command -v qcc >/dev/null || { echo "qcc not on PATH after loading the QNX environment" >&2; exit 1; }

if [ ! -d "$SRC/.git" ]; then
  mkdir -p "$HERE/build"
  git init -q "$SRC"
  git -C "$SRC" fetch -q --depth 1 "$UPSTREAM_URL" tag "$UPSTREAM_TAG"
  git -C "$SRC" -c advice.detachedHead=false checkout -q "$UPSTREAM_TAG"
  git -C "$SRC" -c user.name=build -c user.email=build@localhost am -q "$HERE"/patches/*.patch
  echo "upstream $UPSTREAM_TAG cloned, $(ls "$HERE"/patches/*.patch | wc -l) patches applied"
fi

VERSION=$(sed -n 's/^VERSION = //p' "$SRC/Makefile")
for A in ${*:-x86_64 aarch64le}; do
  OUT=$HERE/out/$A; OBJ=$HERE/build/obj-$A; mkdir -p "$OUT" "$OBJ"
  CC="qcc -Vgcc_nto$A"
  CFLAGS="-O2 -Wall -Wno-unused-parameter -Wno-sign-compare -Wno-incompatible-pointer-types -Wno-format
    -D_GNU_SOURCE -D_QNX_SOURCE -DVERSION=$VERSION
    -I$SRC/src/qnx -I$SRC/src/include -include $SRC/src/qnx/qnx-compat.h"
  LIB=""
  for f in histogram rt-error rt-get_cpu rt-numa rt-sched rt-utils; do
    $CC $CFLAGS -c "$SRC/src/lib/$f.c" -o "$OBJ/$f.o"; LIB="$LIB $OBJ/$f.o"
  done
  $CC $CFLAGS -I"$SRC/src/cyclictest" "$SRC/src/cyclictest/cyclictest.c" $LIB -o "$OUT/cyclictest" -lm
  $CC $CFLAGS "$SRC/src/hackbench/hackbench.c" $LIB -o "$OUT/hackbench" -lm -lsocket
  echo "built out/$A: cyclictest hackbench"
done
