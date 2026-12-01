#!/usr/bin/env bash
# Check usd.env and print release=<RELEASE> (the workflow reads it).
#
#   scripts/check_env.sh [--remote]
#
# --remote also checks that OpenUSD's tag still names OPENUSD_COMMIT.
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

if [ "${1:-}" = --remote ]; then
  # An annotated tag lists twice; its ^{} line is the commit.
  refs=$(git ls-remote --tags "$USD_REPO" "refs/tags/$OPENUSD_TAG" "refs/tags/$OPENUSD_TAG^{}")
  sha=$(awk '$2 ~ /\^\{\}$/ { print $1 }' <<< "$refs")
  [ -n "$sha" ] || sha=$(awk 'NR == 1 { print $1 }' <<< "$refs")
  [ -n "$sha" ] || die "OpenUSD has no tag $OPENUSD_TAG"
  [ "$sha" = "$OPENUSD_COMMIT" ] || die "OpenUSD's $OPENUSD_TAG is $sha, usd.env says $OPENUSD_COMMIT"
  echo "OpenUSD's $OPENUSD_TAG is $OPENUSD_COMMIT, as usd.env says" >&2
fi
echo "release=$RELEASE"
