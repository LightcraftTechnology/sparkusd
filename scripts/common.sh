# shellcheck shell=bash
# Sourced by the scripts beside it: usd.env, fetching OpenUSD, and the release's state on GitHub.
# Bash 3.2 (macOS's) is enough.

SPARKUSD_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
USD_REPO=https://github.com/PixarAnimationStudios/OpenUSD.git
# Sources and build trees (SPARKUSD_WORK= puts them elsewhere: Windows wants a short path).
WORK=${SPARKUSD_WORK:-$SPARKUSD_ROOT/.work}
# The repo whose releases these are (GH_REPO, as gh itself reads it, in CI).
REPO=${GH_REPO:-LightcraftTechnology/sparkusd}
# Every release carries these, after "<RELEASE>-".
PLATFORM_FILES="macos-arm64.tar.gz ios-arm64.tar.gz windows-x64.tar.gz linux-x64.tar.gz wasm64.txt"
# What decides a release file's contents (relative to the repo). A change here is a new
# RELEASE (check_release_bump.sh), and release.sh uploads a file only if these match main's.
RECIPE_PATHS=(usd.env wasm scripts/common.sh scripts/build_apple.sh scripts/build_linux.sh
  scripts/build_windows.cmd scripts/build_wasm.sh scripts/check_cmake_version.cmake scripts/package.sh)

die() { echo "error: $*" >&2; exit 1; }

# usd.env as exported variables, its shape checked.
load_env() {
  local key value version
  while IFS='=' read -r key value || [ -n "$key" ]; do
    key=${key%$'\r'}
    value=${value%$'\r'}
    case "$key" in
      '' | '#'*) continue ;;
      RELEASE | OPENUSD_TAG | OPENUSD_COMMIT | MACOS_MIN | IOS_MIN | EMSDK_VERSION | ONETBB_TAG) ;;
      *) die "usd.env: unknown key $key" ;;
    esac
    printf -v "$key" '%s' "$value"
    export "${key?}"
  done < "$SPARKUSD_ROOT/usd.env"

  [[ ${OPENUSD_TAG:-} =~ ^v[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "usd.env: OPENUSD_TAG '${OPENUSD_TAG:-}' isn't vYY.MM or vYY.MM.P"
  [[ ${OPENUSD_COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || die "usd.env: OPENUSD_COMMIT isn't a full commit hash"
  version=${OPENUSD_TAG#v}
  [[ ${RELEASE:-} =~ ^usd-${version//./\\.}-[1-9][0-9]*$ ]] || die "usd.env: RELEASE '${RELEASE:-}' should be usd-$version-<n>"
  [[ ${MACOS_MIN:-} =~ ^[0-9]+\.[0-9]+$ && ${IOS_MIN:-} =~ ^[0-9]+\.[0-9]+$ ]] || die "usd.env: MACOS_MIN and IOS_MIN are like 15.0"
  [ -n "${EMSDK_VERSION:-}" ] && [ -n "${ONETBB_TAG:-}" ] || die "usd.env: EMSDK_VERSION and ONETBB_TAG are needed"
}

# OpenUSD at OPENUSD_TAG in $1, only that commit (build_usd.py needs the tree, not the history).
fetch_usd() {
  local src=$1 head
  if [ ! -d "$src/.git" ]; then
    mkdir -p "$src"
    git init -q "$src"
    git -C "$src" remote add origin "$USD_REPO"
  fi
  git -C "$src" remote set-url origin "$USD_REPO"
  git -C "$src" fetch -q --depth 1 origin "+refs/tags/$OPENUSD_TAG:refs/tags/$OPENUSD_TAG"
  git -C "$src" checkout -q --detach "refs/tags/$OPENUSD_TAG"
  head=$(git -C "$src" rev-parse HEAD)
  [ "$head" = "$OPENUSD_COMMIT" ] || die "OpenUSD's $OPENUSD_TAG is $head now, usd.env says $OPENUSD_COMMIT"
  git -C "$src" diff --quiet HEAD || die "$src has changes to OpenUSD's own files: this repo builds OpenUSD unmodified"
}

# "true", "false", or "none" when the release doesn't exist yet.
release_is_draft() {
  gh release view "$RELEASE" --repo "$REPO" --json isDraft -q .isDraft 2>/dev/null || echo none
}

# The release's file names, one per line.
release_assets() {
  gh release view "$RELEASE" --repo "$REPO" --json assets -q '.assets[].name' 2>/dev/null || true
}

# The draft release to upload to: made here if there's none yet, its tag to go on commit $1
# (default HEAD) when it's published; refused once published.
ensure_draft_release() {
  local target=${1:-$(git -C "$SPARKUSD_ROOT" rev-parse HEAD)}
  case "$(release_is_draft)" in
    true) ;;
    false) die "$RELEASE is published, and a published release never changes. To build again, raise RELEASE in usd.env" ;;
    none)
      gh release create "$RELEASE" --repo "$REPO" --draft \
        --target "$target" --title "$RELEASE" \
        --notes "OpenUSD $OPENUSD_TAG ($OPENUSD_COMMIT), built for every platform by this repo's recipes at this tag. Each file's SPARKUSD.json says how it was built; $RELEASE-wasm64.txt names the wasm image." \
        > /dev/null
      echo "made the draft release $RELEASE"
      ;;
  esac
}

# Is version $1 later than version $2 (dotted numbers)?
version_gt() {
  local IFS=.
  local -a a b
  read -r -a a <<< "$1"
  read -r -a b <<< "$2"
  local i
  for i in 0 1 2; do
    if [ "${a[i]:-0}" -gt "${b[i]:-0}" ]; then return 0; fi
    if [ "${a[i]:-0}" -lt "${b[i]:-0}" ]; then return 1; fi
  done
  return 1
}

# Every Mach-O binary under $1 is for platform $2 (MACOS, IOS) and runs on $3 or later.
check_apple_binaries() {
  local dir=$1 want=$2 min=$3 f info platform minos bad=0 checked=0
  while IFS= read -r -d '' f; do
    file -b "$f" | grep -q '^Mach-O' || continue
    info=$(vtool -show-build "$f" 2> /dev/null) || continue
    platform=$(awk '$1 == "platform" { print $2; exit }' <<< "$info")
    minos=$(awk '$1 == "minos" { print $2; exit }' <<< "$info")
    checked=$((checked + 1))
    if [ "$platform" != "$want" ]; then
      echo "  ${f#"$dir"/}: built for $platform, not $want" >&2
      bad=1
    elif version_gt "$minos" "$min"; then
      echo "  ${f#"$dir"/}: needs $want $minos, later than $min" >&2
      bad=1
    fi
  done < <(find "$dir" -type f -print0)
  [ "$checked" -gt 0 ] || die "no Mach-O binaries in $dir"
  [ "$bad" = 0 ] || die "binaries above don't fit $want $min"
  echo "all $checked binaries are $want, $min or earlier"
}
