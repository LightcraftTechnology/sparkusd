# OpenUSD and oneTBB for the browser: static wasm64 libraries in the pinned Emscripten image,
# for sparkcore's wasm build with SPARK_WITH_USD. The image is the build environment too:
# sparkcore's wasm code compiles in it, with the same Emscripten.
#
#   scripts/build_wasm.sh       (it passes usd.env's versions; they have no defaults here)
#
# The installs land in /opt/usd_wasm64 and /opt/tbb_wasm64 (USD_ROOT / TBB_ROOT in the image).
#
# The recipe is lightcraft's openusd-web/docker/Dockerfile, which the web has shipped since
# the OpenUSD cutover, with one change: wasm exceptions instead of JavaScript ones, because
# sparkcore-web builds the whole program with -fwasm-exceptions and the whole link should have
# one exception model. Exceptions have to be on at all: USD throws and catches internally as
# normal control flow (relationship targets, Pcp, the .usda parser), and with catching off
# each throw aborts the module. USD's own CMake adds -fexceptions on Emscripten
# (cmake/defaults/ProjectDefaults.cmake); -fwasm-exceptions here wins, and the installed
# libraries have no invoke_ imports (llvm-nm -u).
#
# wasm64 (MEMORY64) because a 32-bit heap can't hold large scenes, and -pthread because oneTBB
# needs threads.

ARG EMSDK_VERSION
FROM emscripten/emsdk:${EMSDK_VERSION}

ARG OPENUSD_TAG
ARG OPENUSD_COMMIT
ARG ONETBB_TAG
ARG SPARKUSD_RELEASE
# The compile is memory-bound: some USD sources take 1-2 GB each.
ARG JOBS=4

LABEL org.opencontainers.image.source="https://github.com/LightcraftTechnology/sparkusd" \
      org.opencontainers.image.description="OpenUSD ${OPENUSD_TAG} and oneTBB ${ONETBB_TAG}, wasm64, in Emscripten ${EMSDK_VERSION}"

RUN test -n "${OPENUSD_TAG}" && test -n "${OPENUSD_COMMIT}" && test -n "${ONETBB_TAG}" \
        && test -n "${SPARKUSD_RELEASE}" \
        || { echo "build with scripts/build_wasm.sh (it passes usd.env's versions)" >&2; exit 1; }

RUN apt-get update && apt-get install -y --no-install-recommends \
        git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build

# ---- oneTBB ----
RUN git clone --depth 1 --branch ${ONETBB_TAG} https://github.com/oneapi-src/oneTBB.git \
    && emcmake cmake -S oneTBB -B tbb_build \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/opt/tbb_wasm64 \
        -DBUILD_SHARED_LIBS=OFF \
        -DTBB_TEST=OFF -DTBB_EXAMPLES=OFF -DTBB_STRICT=OFF \
        -DCMAKE_CXX_FLAGS="-pthread -sMEMORY64=1 -fwasm-exceptions" \
        -DCMAKE_C_FLAGS="-pthread -sMEMORY64=1 -fwasm-exceptions" \
        -DCMAKE_EXE_LINKER_FLAGS="-pthread -sMEMORY64=1 -fwasm-exceptions" \
    && cmake --build tbb_build --target install -j ${JOBS} \
    && rm -rf oneTBB tbb_build

# ---- OpenUSD core: no imaging, Python, examples or tests; the tag checked against its commit ----
RUN git clone --depth 1 --branch ${OPENUSD_TAG} https://github.com/PixarAnimationStudios/OpenUSD.git \
    && test "$(git -C OpenUSD rev-parse HEAD)" = "${OPENUSD_COMMIT}" \
        || { echo "OpenUSD's ${OPENUSD_TAG} isn't ${OPENUSD_COMMIT} any more" >&2; exit 1; } \
    && emcmake cmake -S OpenUSD -B usd_build \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/opt/usd_wasm64 \
        -DCMAKE_PREFIX_PATH=/opt/usd_wasm64 \
        -DCMAKE_FIND_ROOT_PATH=/opt/tbb_wasm64 \
        -DBUILD_SHARED_LIBS=OFF \
        -DPXR_BUILD_IMAGING=OFF \
        -DPXR_BUILD_EXAMPLES=OFF \
        -DPXR_BUILD_TESTS=OFF \
        -DPXR_ENABLE_PYTHON_SUPPORT=FALSE \
        -DCMAKE_CXX_FLAGS="-pthread --use-port=zlib -sMEMORY64=1 -fwasm-exceptions" \
        -DCMAKE_C_FLAGS="-pthread --use-port=zlib -sMEMORY64=1 -fwasm-exceptions" \
        -DCMAKE_EXE_LINKER_FLAGS="-pthread -sMEMORY64=1 -fwasm-exceptions" \
    && cmake --build usd_build --target install -j ${JOBS} \
    && rm -rf OpenUSD usd_build

# ---- Node for the tests ----
# The emsdk's Node 22 predates the finished memory64 JS API: it rejects the BigInt sizes
# Emscripten passes to WebAssembly.Memory, so a wasm64 test can't start. Node 24 has it. Put
# first on PATH; Emscripten's own NODE_JS is left alone.
ARG NODE_VERSION=v24.22.1
ARG NODE_SHA256_ARM64=dbabf7a1cbf947e6059ffad2c27b80041db97dea1e553b62afdee7f13fca336e
ARG NODE_SHA256_X64=6c172a9ab6718f7b801fb5a7bd486af2ee5e32758086a04b84fcce2aa77095e6
RUN arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
         arm64) node_arch=arm64; sha="$NODE_SHA256_ARM64" ;; \
         amd64) node_arch=x64;   sha="$NODE_SHA256_X64" ;; \
         *) echo "no Node for $arch" >&2; exit 1 ;; \
       esac \
    && tarball="node-${NODE_VERSION}-linux-${node_arch}.tar.xz" \
    && curl -fsSLO "https://nodejs.org/dist/${NODE_VERSION}/${tarball}" \
    && echo "${sha}  ${tarball}" | sha256sum -c - \
    && mkdir -p /opt/node && tar -xJf "$tarball" -C /opt/node --strip-components=1 \
    && rm "$tarball"
ENV PATH=/opt/node/bin:$PATH

ENV USD_ROOT=/opt/usd_wasm64 \
    TBB_ROOT=/opt/tbb_wasm64 \
    OPENUSD_TAG=${OPENUSD_TAG} \
    ONETBB_TAG=${ONETBB_TAG} \
    SPARKUSD_RELEASE=${SPARKUSD_RELEASE}

WORKDIR /src
