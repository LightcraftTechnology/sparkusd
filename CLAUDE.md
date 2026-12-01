# sparkusd

Recipes that build OpenUSD for every platform Spark runs on and publish them as one GitHub release (README.md). The consumers are siblings of this repo: `../sparkcore`, `../sparkai` (sparkpy's wheels), `../sparkmobile`, `../sparkmcp` (the hosted image) and `../lightcraft` (the web's wasm build).

## Working rules

- **Never run git commands that change state** (branch, add, commit, push) unless explicitly told to, and never create, edit or upload to a GitHub release unless told to. Read-only git and `gh release view/list` are fine.
- **A published release never changes.** A change to any recipe (`usd.env`, `scripts/build_*`, `scripts/common.sh`, `scripts/package.sh`, `wasm/`) means a new `RELEASE` in `usd.env`.
- **OpenUSD is built unmodified**, from the tag in `usd.env`, checked against its commit.
- `usd.env` is the one place versions live; the scripts and the workflow read it, the Dockerfile gets them as build args.
- Scripts run on macOS's bash 3.2 and Git's bash on Windows; `build_windows.cmd` is cmd.
