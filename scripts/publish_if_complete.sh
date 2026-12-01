#!/usr/bin/env bash
# Publish the release once every platform's file is on it. Until then it stays a draft, which
# only people with write access see, so nothing can pin a release that lacks a platform.
# Run by CI after its builds and by release.sh after the Mac's: whichever is last.
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

# Published already, or not there at all
case "$(release_is_draft)" in
  false) echo "$RELEASE is published"; exit 0 ;;
  none) echo "$RELEASE doesn't exist yet"; exit 0 ;;
esac

# Every platform's file
assets=$(release_assets)
missing=
for suffix in $PLATFORM_FILES; do
  grep -qx "$RELEASE-$suffix" <<< "$assets" || missing="$missing $RELEASE-$suffix"
done
if [ -n "$missing" ]; then
  echo "$RELEASE stays a draft until it has:$missing"
  exit 0
fi

gh release edit "$RELEASE" --repo "$REPO" --draft=false > /dev/null
echo "published $RELEASE"
