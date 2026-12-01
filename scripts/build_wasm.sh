#!/usr/bin/env bash
# Build the wasm image (wasm/Dockerfile) with usd.env's versions.
#
#   scripts/build_wasm.sh       (IMAGE= names it; default sparkusd-wasm:<RELEASE>)
#
# Needs Docker. About twenty minutes; JOBS= caps the parallel compile (default 4: some USD
# sources take 1-2 GB of memory each).
set -euo pipefail
source "$(dirname "$0")/common.sh"
load_env

image=${IMAGE:-sparkusd-wasm:$RELEASE}
docker build \
  --build-arg "EMSDK_VERSION=$EMSDK_VERSION" \
  --build-arg "OPENUSD_TAG=$OPENUSD_TAG" \
  --build-arg "OPENUSD_COMMIT=$OPENUSD_COMMIT" \
  --build-arg "ONETBB_TAG=$ONETBB_TAG" \
  --build-arg "SPARKUSD_RELEASE=$RELEASE" \
  --build-arg "JOBS=${JOBS:-4}" \
  -t "$image" \
  "$SPARKUSD_ROOT/wasm"
echo "built $image"
