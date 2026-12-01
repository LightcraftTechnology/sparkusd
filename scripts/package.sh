#!/usr/bin/env bash
# Pack an OpenUSD install into dist/<RELEASE>-<platform>.tar.gz, one top folder of that name,
# with SPARKUSD.json in it saying what it is and how it was built.
#
#   scripts/package.sh macos-arm64|ios-arm64|windows-x64|linux-x64 INSTALL_DIR
#
# Runs on macOS, Linux and Windows (Git's bash).
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

platform=${1:-}
install=${2:-}
case "$platform" in
  macos-arm64) min_os=$MACOS_MIN ;;
  ios-arm64) min_os=$IOS_MIN ;;
  windows-x64 | linux-x64) min_os= ;;
  *) die "usage: package.sh macos-arm64|ios-arm64|windows-x64|linux-x64 INSTALL_DIR" ;;
esac
[ -d "$install/include/pxr" ] || [ -d "$install/frameworks/OpenUSD.framework" ] \
  || die "no OpenUSD install in '$install'"

name=$RELEASE-$platform
# Staged inside the repo whatever SPARKUSD_WORK says (on Windows that's a cmd-style path).
stage=$SPARKUSD_ROOT/.work/stage
dist=$SPARKUSD_ROOT/dist

# The install, without build_usd.py's own trees if they ended up inside it
rm -rf "${stage:?}/$name"
mkdir -p "$stage/$name" "$dist"
shopt -s nullglob dotglob
for entry in "$install"/*; do
  case "$(basename "$entry")" in build | src) continue ;; esac
  cp -pPR "$entry" "$stage/$name/"
done
shopt -u nullglob dotglob

# What it is
commit=$(git -C "$SPARKUSD_ROOT" rev-parse -q --verify HEAD 2> /dev/null || echo unknown)
if [ -z "$(git -C "$SPARKUSD_ROOT" status --porcelain 2> /dev/null)" ]; then dirty=false; else dirty=true; fi
case "$(uname -s)" in
  Darwin) toolchain=$(xcodebuild -version 2> /dev/null | tr '\n' ' ') ;;
  # sed reads to the end: head would stop early and kill the writer (exit 141 under pipefail)
  Linux) toolchain="$(c++ --version | sed -n 1p); $(ldd --version 2>&1 | sed -n 1p)" ;;
  *) toolchain="MSVC ${VCToolsVersion:-unknown}" ;;
esac
if [ -n "${GITHUB_RUN_ID:-}" ]; then
  built_by="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
else
  built_by=local
fi
clean() { printf '%s' "$1" | tr -d '"\\' | sed 's/ *$//'; }
cat > "$stage/$name/SPARKUSD.json" << EOF
{
  "release": "$RELEASE",
  "platform": "$platform",
  "openusd_tag": "$OPENUSD_TAG",
  "openusd_commit": "$OPENUSD_COMMIT",
  "min_os": "$min_os",
  "sparkusd_commit": "$commit",
  "sparkusd_dirty": $dirty,
  "toolchain": "$(clean "$toolchain")",
  "built_by": "$built_by",
  "built_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF

# Pack. Relative paths: GNU tar (Git's bash on Windows) reads "C:" as a remote host.
# COPYFILE_DISABLE keeps macOS's tar from adding ._ files.
(cd "$stage" && COPYFILE_DISABLE=1 tar -czf "$name.tar.gz" "$name")
mv -f "$stage/$name.tar.gz" "$dist/"
rm -rf "${stage:?}/$name"

if command -v sha256sum > /dev/null; then sum=$(sha256sum "$dist/$name.tar.gz"); else sum=$(shasum -a 256 "$dist/$name.tar.gz"); fi
echo "packed: ${sum%% *}  dist/$name.tar.gz ($(du -h "$dist/$name.tar.gz" | cut -f1))"
