#!/usr/bin/env bash
# For a pull request: a change to how anything is built needs a new RELEASE in usd.env, unless
# the release it keeps has no files yet. Otherwise one release would hold files built two ways.
#
#   scripts/check_release_bump.sh BASE      (e.g. origin/main)
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

base=${1:?usage: check_release_bump.sh BASE}

# What decides the files' contents
changed=$(git -C "$SPARKUSD_ROOT" diff --name-only "$base"...HEAD -- "${RECIPE_PATHS[@]}")
if [ -z "$changed" ]; then
  echo "no recipe changes"
  exit 0
fi

# A new release name: fine
old=$(git -C "$SPARKUSD_ROOT" show "$base:usd.env" 2> /dev/null | sed -n 's/^RELEASE=//p' | tr -d '\r')
if [ "$old" != "$RELEASE" ]; then
  echo "recipe changes, and a new release: ${old:-none} -> $RELEASE"
  exit 0
fi

# The same name: only while that release has no files
if [ -n "$(release_assets)" ]; then
  die "this changes the recipe ($(echo $changed)), but $RELEASE has files already. Raise RELEASE in usd.env"
fi
echo "recipe changes; $RELEASE has no files yet, so it can still take them"
