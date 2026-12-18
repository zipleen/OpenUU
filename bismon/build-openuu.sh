#!/usr/bin/env bash
# Builds the stripped OpenUU app (client and host in one app, with bismon/patches: no internet calls). For tests only;
# the app that we release is Bismon Window Host (bismon/window-host).
#
#   bismon/build-openuu.sh
#   OPENUU_CODESIGN_IDENTITY="Developer ID Application: Name (TEAMID)" bismon/build-openuu.sh
#
# Steps: make a clean copy of the committed tree (git worktree of HEAD) in ~/Library/Caches/bismon-openuu/openuu,
# apply bismon/patches there, run upstream's scripts/build-macos.sh (arm64), and copy the app to build/OpenUU.app of
# this repository (git-ignored). The working tree of this repository is never patched. Commit first.
#
# Signing: upstream's script takes OPENUU_CODESIGN_IDENTITY, else the first Developer ID or Apple Development identity
# in the keychain, else ad hoc. To notarize the app afterwards: bismon/notarize.sh build/OpenUU.app
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$HOME/Library/Caches/bismon-openuu/openuu/src"
OUT="${OUT:-$ROOT/build}"
export PATH="$HOME/.cargo/bin:$PATH"
command -v cargo >/dev/null || { echo "error: Rust is not installed (see rustup.rs)." >&2; exit 1; }

echo "==> Clean tree of HEAD with bismon/patches"
mkdir -p "$(dirname "$SRC")"
git -C "$ROOT" worktree remove --force "$SRC" 2>/dev/null || rm -rf "$SRC"
git -C "$ROOT" worktree prune
git -C "$ROOT" worktree add --force --detach "$SRC" HEAD >/dev/null
"$SRC/bismon/apply.sh" "$SRC"
# Keep the Rust build between runs: target/ of the worktree is a link to a folder that the worktree does not own.
mkdir -p "$(dirname "$SRC")/target"
ln -s "$(dirname "$SRC")/target" "$SRC/target"

# Upstream builds with --offline: fetch the crates first (the stand-ins of patch 0007 change Cargo.lock).
unset CARGO_TARGET_DIR   # upstream's script reads the library from target/ of the tree
(cd "$SRC" && cargo fetch)

echo "==> Upstream build (arm64)"
MACOS_ARCH=arm64 "$SRC/scripts/build-macos.sh"

mkdir -p "$OUT"
rm -rf "$OUT/OpenUU.app"
ditto "$SRC/build/OpenUU.app" "$OUT/OpenUU.app"
echo "==> Done: $OUT/OpenUU.app ($("$SRC/bismon/version.sh"), $(git -C "$ROOT" rev-parse --short HEAD))"
