#!/usr/bin/env bash
# Build OpenUSD for Linux: monolithic, no imaging, Python or MaterialX, with oneTBB. The same
# build as Windows', for sparkcore's USD layer on Linux (Spark's hosted MCP executor).
#
#   scripts/build_linux.sh [INSTALL_DIR]     (default: .work/install/linux)
#
# Needs git, a C++17 compiler, Python 3 (PYTHON= picks one) and CMake 3.27 or later. JOBS=
# caps the parallel compile: some USD sources take 1-2 GB of memory each. CI builds it in
# Debian 12 (bookworm), the hosted image's base: a library built against a newer glibc
# wouldn't load there.
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

install=${1:-$WORK/install/linux}
py=${PYTHON:-python3}
jobs=${JOBS:-$(nproc)}

# Tools
command -v git > /dev/null || die "needs git"
command -v "$py" > /dev/null || die "needs $py (or PYTHON=)"
cmake -P "$SPARKUSD_ROOT/scripts/check_cmake_version.cmake"

fetch_usd "$WORK/OpenUSD"

# A fresh install (only cleared inside .work)
case "$install" in
  "$WORK"/*) rm -rf "$install" ;;
esac
mkdir -p "$install"
install=$(cd "$install" && pwd)

# Build
"$py" "$WORK/OpenUSD/build_scripts/build_usd.py" \
  --build-monolithic \
  --onetbb \
  --no-python \
  --no-imaging \
  --no-materialx \
  --no-examples \
  --no-tutorials \
  --no-tools \
  --no-docs \
  --no-tests \
  -j "$jobs" \
  --src "$WORK/deps-linux" \
  --build "$WORK/build-linux" \
  "$install"

grep -E '#define PXR_[A-Z]*_VERSION ' "$install/include/pxr/pxr.h"
echo "OpenUSD $OPENUSD_TAG for Linux installed in $install"
