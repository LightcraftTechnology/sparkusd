#!/usr/bin/env bash
# Build OpenUSD for macOS or iOS on this Mac: monolithic, no Python, with imaging (Storm on
# Metal) and MaterialX, through OpenUSD's own build_usd.py.
#
#   scripts/build_apple.sh macos|ios [INSTALL_DIR]     (default: .work/install/<platform>)
#
# macos: what sparkcore's USD layers and renderer link (its cmake/FindSparkUSD.cmake) and
#        sparkpy's macOS wheel bundles.
# ios:   Pixar's OpenUSD.framework (build_usd.py builds a framework for iOS since v26.x),
#        for sparkmobile.
#
# Needs Xcode, Python 3 (PYTHON= picks one) and CMake 3.27 or later. 30-60+ minutes each.
# OpenUSD's source goes in .work/OpenUSD; build_usd.py's downloads and build trees in .work too.
# To release, use scripts/release.sh, which runs this.
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

# Platform, and its oldest OS
platform=${1:-}
case "$platform" in
  macos) min=$MACOS_MIN; vtool_platform=MACOS ;;
  ios) min=$IOS_MIN; vtool_platform=IOS ;;
  *) die "usage: build_apple.sh macos|ios [INSTALL_DIR]" ;;
esac
install=${2:-$WORK/install/$platform}
py=${PYTHON:-python3}

# Tools
[ "$(uname -s)" = Darwin ] || die "this builds on macOS"
[ "$(uname -m)" = arm64 ] || die "this builds on Apple silicon (the builds are arm64)"
command -v "$py" > /dev/null || die "needs $py (or PYTHON=)"
xcrun --find clang > /dev/null 2>&1 || die "needs Xcode"
cmake -P "$SPARKUSD_ROOT/scripts/check_cmake_version.cmake"

fetch_usd "$WORK/OpenUSD"

# A fresh install: build_usd.py installs over what's there, so old files would stay. Only
# cleared inside .work; somewhere else (../USDInstall-macOS, say) is yours to clear.
case "$install" in
  "$WORK"/*) rm -rf "$install" ;;
esac
mkdir -p "$install"
install=$(cd "$install" && pwd)

# The oldest OS. build_usd.py sets none, so the binaries would otherwise need the OS of the
# Mac that built them. CMake builds take CMAKE_OSX_DEPLOYMENT_TARGET; the others (TBB's
# makefiles) read the environment, and clang refuses both variables at once.
if [ "$platform" = macos ]; then
  export MACOSX_DEPLOYMENT_TARGET=$min
  unset IPHONEOS_DEPLOYMENT_TARGET
  target=()
else
  export IPHONEOS_DEPLOYMENT_TARGET=$min
  unset MACOSX_DEPLOYMENT_TARGET
  target=(--build-target iOS)
fi

# Build. Ad-hoc signed (--codesign-id=-): build_usd.py would otherwise sign with the first
# Apple Development identity in this Mac's keychain. Apps sign what they embed themselves.
# The =value forms: argparse takes a separate value starting with "-" for another option.
"$py" "$WORK/OpenUSD/build_scripts/build_usd.py" \
  ${target[@]+"${target[@]}"} \
  --build-monolithic \
  --no-python \
  --materialx \
  --codesign-id=- \
  "--cmake-build-args=-DCMAKE_OSX_DEPLOYMENT_TARGET=$min" \
  --src "$WORK/deps-$platform" \
  --build "$WORK/build-$platform" \
  "$install"

# macOS: embedding tools (bundle_macos.py, Xcode) can't copy symlinks, so each MaterialX
# dylib that's a link becomes a copy of what it points at.
if [ "$platform" = macos ]; then
  (
    cd "$install/lib"
    for link in libMaterialX*.dylib; do
      if [ -L "$link" ]; then
        target_file=$(readlink "$link")
        rm "$link" && cp "$target_file" "$link"
      fi
    done
  )
fi

check_apple_binaries "$install" "$vtool_platform" "$min"
echo "OpenUSD $OPENUSD_TAG for $platform installed in $install"
