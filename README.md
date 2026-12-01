# sparkusd

Lightcraft's builds of [OpenUSD](https://github.com/PixarAnimationStudios/OpenUSD): one OpenUSD release, built for every platform Spark runs on, published as one GitHub release. sparkcore, sparkpy's wheels, sparkmobile, the hosted MCP and the web's engine build all download one of these instead of building USD themselves.

This repo holds recipes, not OpenUSD's code. Every build is Pixar's source at a release tag, unmodified, checked against the commit `usd.env` names.

## What a release has

A release `usd-26.08-1` is OpenUSD v26.08, recipe revision 1. Each file is a `.tar.gz` with one top folder of the same name, and `SPARKUSD.json` inside that says which OpenUSD, which recipe commit, which toolchain, and the minimum OS.

| File | Built by | What | Used by |
|---|---|---|---|
| `usd-26.08-1-macos-arm64.tar.gz` | your Mac | monolithic `libusd_ms.dylib` with imaging (Storm on Metal) and MaterialX, no Python; TBB 2020.3; macOS 15+ | sparkcore's USD layers and renderer, sparkpy's macOS wheel |
| `usd-26.08-1-ios-arm64.tar.gz` | your Mac | Pixar's `OpenUSD.framework` with imaging and MaterialX, no Python; iOS 18+ | sparkmobile |
| `usd-26.08-1-windows-x64.tar.gz` | CI | monolithic `usd_ms.dll`, no imaging, Python or MaterialX; oneTBB 2021.12 | sparkcore's USD layer, sparkpy's Windows wheel |
| `usd-26.08-1-linux-x64.tar.gz` | CI, in Debian 12 | the same build as Windows' | the hosted MCP executor |
| `usd-26.08-1-wasm64.txt` | CI | the name and digest of the wasm image, `ghcr.io/lightcrafttechnology/sparkusd-wasm:usd-26.08-1`: Emscripten with OpenUSD and oneTBB as static wasm64 libraries | sparkcore's wasm build and CI, the web's `build-wasm.mjs` |

A release stays a **draft** until all five files are on it, then it's published. Only published releases are for use.

## Getting one

```sh
gh release download usd-26.08-1 --repo LightcraftTechnology/sparkusd --pattern '*-macos-arm64.tar.gz'
tar -xzf usd-26.08-1-macos-arm64.tar.gz      # -> usd-26.08-1-macos-arm64/{include,lib,plugin,...}
```

The repo is private, so this needs `gh auth login` with read access. Another repo's CI needs a token that can read this one (a GitHub App's, or a fine-grained token); its own `GITHUB_TOKEN` can't. The wasm image is pulled from GHCR; give a repo read access under the package's settings ("Manage Actions access"), and its `GITHUB_TOKEN` can pull it.

## Making a release

1. **Change `usd.env` and commit it.** A new OpenUSD: `OPENUSD_TAG`, `OPENUSD_COMMIT` (what the tag names: `git ls-remote --tags https://github.com/PixarAnimationStudios/OpenUSD.git vYY.MM`) and `RELEASE=usd-YY.MM-1`. A change to how it's built (a script, a flag, a minimum OS): raise `RELEASE`'s last number. A pull request fails if it changes a recipe and keeps a release name that already has files.
2. **On your Mac:**
   ```sh
   scripts/release.sh
   ```
   It builds macOS and iOS (an hour or two), pushes the commit to main, and uploads the two files to the draft release. The push starts CI, which builds Windows, Linux and wasm (an hour or so) and uploads those. Whichever finishes last publishes the release. It needs Xcode, Python 3, CMake 3.27+ and `gh` signed in, and checks all of that, and that the push can go through, before the long build.
3. **Move the consumers** to it, each in its own change.

If the push fails after the build (someone pushed meanwhile), the files are in `dist/`: pull (rebase), push, and run `scripts/release.sh --upload`. It uploads a file only if the recipe on main is the one the file was built from, compared by content, so a rebase doesn't mean building again.

To try a recipe change before pushing it: `scripts/release.sh --build-only` builds and packs into `dist/` and goes no further. For the CI platforms, run the workflow by hand on a branch (Actions, "build", Run workflow): it builds into the run's artifacts and uploads nothing.

## Building one platform yourself

Each script builds into `.work/install/<platform>` unless given a folder, from OpenUSD at the tag in `.work/OpenUSD`:

```sh
scripts/build_apple.sh macos [DIR]       # or ios
scripts/build_linux.sh [DIR]
scripts\build_windows.cmd [DIR]          # from an x64 developer prompt
scripts/build_wasm.sh                    # the Docker image, sparkusd-wasm:<RELEASE>
scripts/package.sh <platform> DIR        # DIR packed into dist/, as a release file
```

## Rules

- **A published release never changes.** No file is replaced or rebuilt under the same name; a fix is a new `RELEASE`. The scripts refuse to upload to a published release, and CI only builds what a release lacks.
- **OpenUSD unmodified.** If we ever need to patch it, that's a fork of OpenUSD that `usd.env` points at, decided first.
- **One OpenUSD for every platform.** A release builds all five from the same tag.

## Notes

- **Minimum OS.** `build_usd.py` sets none, so a build would otherwise need the OS of the Mac that built it. `build_apple.sh` sets `MACOS_MIN` / `IOS_MIN` and then checks every binary (`vtool`).
- **Signing.** The Apple builds are ad-hoc signed (`--codesign-id -`). Otherwise `build_usd.py` signs with the first Apple Development identity in the building Mac's keychain. Apps sign what they embed.
- **iOS is a framework now.** Since v26.x `build_usd.py` builds Pixar's `OpenUSD.framework` for iOS, with its plugins inside. That replaces sparkmobile's own wrapping (`scripts/wrap-dylibs-as-frameworks.sh`, the MaterialX copy, the plugin-copy build phase and `PXR_INSTALL_LOCATION`), and is checked when sparkmobile moves to it.
- **TBB differs.** macOS and iOS use `build_usd.py`'s default TBB (2020.3); Windows, Linux and wasm use oneTBB 2021.12, as the web always has. Moving the Apple builds to oneTBB (`--onetbb`) is a recipe change of its own.
- **The wasm image** is the recipe from lightcraft's `openusd-web`, with wasm exceptions; the comments in `wasm/Dockerfile` say why. It's also the compiler sparkcore's wasm code builds with, so a new Emscripten is a new release.
