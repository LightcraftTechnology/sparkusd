#!/usr/bin/env bash
# Make a release, starting on this Mac: build macOS and iOS, push the recipe to main (CI then
# builds Windows, Linux and wasm), and put the Mac's files on the draft release. Whichever of
# this and CI finishes last publishes it (README.md, "Making a release").
#
#   scripts/release.sh                     build, push to main, upload
#   scripts/release.sh --build-only        build and pack into dist/; no push, no upload
#   scripts/release.sh --upload            upload what dist/ has (after a push that failed,
#                                          or when main got there another way)
#   ... [macos] [ios]                      only these (default: both)
#
# Builds from a clean, committed checkout. Uploads a file only if the recipe on origin/main is
# the one it was built from (by content, not commit: a push may have rebased it), and never a
# file the release has already. Needs Xcode, Python 3, CMake 3.27+, and gh signed in with write
# access to LightcraftTechnology/sparkusd.
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

# ---- arguments ----------------------------------------------------------------------------

mode=all
platforms=()
for arg in "$@"; do
  case "$arg" in
    --build-only) mode=build ;;
    --upload) mode=upload ;;
    macos | ios) platforms+=("$arg") ;;
    *) die "usage: release.sh [--build-only | --upload] [macos] [ios]" ;;
  esac
done
[ ${#platforms[@]} -gt 0 ] || platforms=(macos ios)
git_() { git -C "$SPARKUSD_ROOT" "$@"; }

# origin/main up to date; false when there's none yet (the repo's first push)
fetch_main() {
  git_ ls-remote --exit-code --heads origin main > /dev/null 2>&1 || return 1
  git_ fetch -q origin main
}

# ---- before a long build: everything the push and upload will need ------------------------

if [ "$mode" != build ]; then
  command -v gh > /dev/null || die "needs gh (brew install gh)"
  gh auth status > /dev/null 2>&1 || die "gh isn't signed in (gh auth login)"
  [ "$(release_is_draft)" != false ] || die "$RELEASE is published already: a published release never changes. Raise RELEASE in usd.env"
fi
if [ "$mode" = all ]; then
  [ -z "$(git_ status --porcelain)" ] || die "uncommitted changes: a release is built from committed recipes"
  if fetch_main; then
    git_ merge-base --is-ancestor origin/main HEAD \
      || die "origin/main has commits this checkout lacks: pull (rebase) first, so the push after the build goes through"
    # A changed recipe under a release name that has files already would mix two builds.
    "$SPARKUSD_ROOT/scripts/check_release_bump.sh" origin/main
  fi
fi
if [ "$mode" = build ]; then
  [ -z "$(git_ status --porcelain)" ] || echo "note: uncommitted changes; SPARKUSD.json will say so, and --upload will refuse these files" >&2
fi

# ---- build: each platform the release lacks -----------------------------------------------

if [ "$mode" != upload ]; then
  assets=
  [ "$mode" = all ] && assets=$(release_assets)
  for platform in "${platforms[@]}"; do
    file=$RELEASE-$platform-arm64.tar.gz
    if grep -qx "$file" <<< "$assets"; then
      echo "$file is on $RELEASE already; not building it"
      continue
    fi
    "$SPARKUSD_ROOT/scripts/build_apple.sh" "$platform" "$WORK/install/$platform"
    "$SPARKUSD_ROOT/scripts/package.sh" "$platform-arm64" "$WORK/install/$platform"
  done
fi
[ "$mode" != build ] || exit 0

# ---- push: the recipe to main, so CI builds the rest ---------------------------------------

if [ "$mode" = all ]; then
  if ! git_ push origin HEAD:main; then
    die "the push failed; the builds are in dist/. Pull (rebase), push, then: scripts/release.sh --upload"
  fi
fi

# ---- upload: each built file whose recipe is main's ----------------------------------------

fetch_main || die "origin has no main branch yet: push it first"
main=$(git_ rev-parse origin/main)
ensure_draft_release "$main"
assets=$(release_assets)
for platform in "${platforms[@]}"; do
  file=$RELEASE-$platform-arm64.tar.gz
  path=$SPARKUSD_ROOT/dist/$file
  if grep -qx "$file" <<< "$assets"; then
    echo "$file is on $RELEASE already"
    continue
  fi
  [ -f "$path" ] || die "no dist/$file to upload: build it (scripts/release.sh --build-only $platform)"

  # What it was built from (package.sh's SPARKUSD.json)
  manifest=$(tar -xzOf "$path" "$RELEASE-$platform-arm64/SPARKUSD.json")
  built=$(sed -n 's/.*"sparkusd_commit": "\([0-9a-f]*\)".*/\1/p' <<< "$manifest")
  grep -q '"sparkusd_dirty": false' <<< "$manifest" || die "dist/$file was built with uncommitted changes; build it again from a commit"
  [ -n "$built" ] && git_ cat-file -e "$built^{commit}" 2> /dev/null \
    || die "dist/$file was built from a commit this checkout doesn't have (${built:-unknown})"
  git_ diff --quiet "$built" "$main" -- "${RECIPE_PATHS[@]}" \
    || die "dist/$file was built from a recipe that isn't main's ($built vs origin/main): build it again"

  gh release upload "$RELEASE" "$path" --repo "$REPO"
  echo "uploaded $file (built from ${built:0:12}, the recipe origin/main has)"
done

"$SPARKUSD_ROOT/scripts/publish_if_complete.sh"
