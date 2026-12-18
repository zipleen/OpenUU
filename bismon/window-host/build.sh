#!/usr/bin/env bash
# Builds Bismon Window Host: the small Mac menu bar app that shares windows with Bismon on internal networks only. It is
# the host part of this OpenUU tree with the patches of bismon/patches (the same ones as the patched OpenUU app).
#
#   bismon/window-host/build.sh            Build the app (arm64, macOS 14 or later).
#   OUT=/some/folder bismon/window-host/build.sh
#
# Steps: make a clean copy of the committed tree (git worktree) in the cache and apply bismon/patches there, build
# openuu-core (Rust static library, with the stand-ins of bismon/stubs), copy the upstream Swift files that we compile,
# build the Swift package bismon/window-host, and make the .app with its Info.plist. Commit first: the worktree is made
# from HEAD, so the working tree of this repo is never changed. The app goes to build/ of this repo (git-ignored); the
# intermediate files stay in ~/Library/Caches/bismon-openuu, not in the repo (shared folders are
# slow). Without a signing identity the app is signed ad hoc: macOS then asks again for Screen Recording, Accessibility
# and the Keychain after each build. Set SIGN_IDENTITY to a "Developer ID Application" or "Apple Development" name to
# keep them.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PACKAGE="$ROOT/bismon/window-host"
CACHE="$HOME/Library/Caches/bismon-openuu"
SRC="$CACHE/window-host/src"
UPSTREAM_APP="$SRC/apps/macos/Sources/OpenUUApp"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$CACHE/window-host/target}"
CARGO="${CARGO:-$HOME/.cargo/bin/cargo}"
TRIPLE="aarch64-apple-darwin"
LIB_DIR="$CACHE/window-host/lib"
SWIFT_SCRATCH="$CACHE/window-host/swift"
OUT="${OUT:-$ROOT/build}"

# The name and the bundle id are written once, in AppIdentity.swift.
identity() { sed -n "s/^ *static let $1 = \"\\(.*\\)\"$/\\1/p" "$PACKAGE/Sources/BismonWindowHost/AppIdentity.swift" | head -1; }
APP_NAME="$(identity name)"
BUNDLE_ID="$(identity bundleID)"
EXECUTABLE="BismonWindowHost"
[[ -n "$APP_NAME" && -n "$BUNDLE_ID" ]] || { echo "error: name or bundle id not found in AppIdentity.swift." >&2; exit 1; }

[[ "$(uname)" == "Darwin" && "$(uname -m)" == "arm64" ]] || { echo "error: this script needs a Mac with Apple silicon." >&2; exit 1; }
command -v swift >/dev/null || { echo "error: Xcode or its command line tools are not installed." >&2; exit 1; }
[[ -x "$CARGO" ]] || { echo "error: Rust is not installed ($CARGO not found, see rustup.rs)." >&2; exit 1; }

echo "==> 1/5 Clean tree of HEAD with bismon/patches"
git -C "$ROOT" worktree remove --force "$SRC" 2>/dev/null || rm -rf "$SRC"
git -C "$ROOT" worktree prune
git -C "$ROOT" worktree add --force --detach "$SRC" HEAD >/dev/null
"$SRC/bismon/apply.sh" "$SRC"
VERSION="$("$SRC/bismon/version.sh")"

echo "==> 2/5 openuu-core for $TRIPLE (Rust)"
export MACOSX_DEPLOYMENT_TARGET=14.0
unset SDKROOT
# No path of this Mac in the binary. The encoded form allows spaces in a path.
export CARGO_ENCODED_RUSTFLAGS="--remap-path-prefix=$HOME=/home"$'\x1f'"--remap-path-prefix=$SRC=/src"
export CARGO_PROFILE_RELEASE_STRIP=debuginfo
# Not --locked: the stand-ins of patch 0007 change Cargo.lock.
(cd "$SRC" && "$CARGO" build --release -p openuu-core --target "$TRIPLE")
built="$CARGO_TARGET_DIR/$TRIPLE/release/libopenuu_core.a"
if [[ ! -f "$built" ]]; then
    built="$(ls -t "$CARGO_TARGET_DIR/$TRIPLE/release/deps/"libopenuu_core-*.a 2>/dev/null | head -1 || true)"
fi
[[ -n "$built" && -f "$built" ]] || { echo "error: libopenuu_core.a not found under $CARGO_TARGET_DIR/$TRIPLE/release." >&2; exit 1; }
mkdir -p "$LIB_DIR"
if ! cmp -s "$built" "$LIB_DIR/libopenuu_core.a"; then
    cp "$built" "$LIB_DIR/libopenuu_core.a"
fi
export OPENUU_CORE_LIB_DIR="$LIB_DIR"

# The C header of the patched core (patch 0005 adds functions). Ignored by git, like the Swift copies below.
cp "$SRC/crates/openuu-core/include/openuu_core.h" "$PACKAGE/Sources/COpenUUCore/openuu_core.h"

echo "==> 3/5 Upstream Swift files"
# The internal types of upstream must be in our module. SwiftPM takes no source path outside the package, so the
# files are copied (read only; edit them through a patch in bismon/patches). The folder is ignored by git.
# Not copied, replaced by our own files: Shared/Localization.swift (L10n.swift) and Shared/OpenUULogger.swift.
UPSTREAM_COPY="$PACKAGE/Sources/BismonWindowHost/Upstream"
SHARED_FILES=(OpenUUBridge SessionLink PowerAssertion ClipboardSyncManager IconCompositor)
if [[ -d "$UPSTREAM_COPY" ]]; then chmod -R u+w "$UPSTREAM_COPY"; rm -rf "$UPSTREAM_COPY"; fi
mkdir -p "$UPSTREAM_COPY"
cp "$UPSTREAM_APP"/Host/*.swift "$UPSTREAM_COPY/"
for name in "${SHARED_FILES[@]}"; do cp "$UPSTREAM_APP/Shared/$name.swift" "$UPSTREAM_COPY/"; done
chmod a-w "$UPSTREAM_COPY"/*.swift
[[ "$(ls "$UPSTREAM_COPY" | wc -l | tr -d ' ')" -ge 16 ]] || { echo "error: expected at least 11 Host and 5 Shared files from upstream." >&2; exit 1; }

echo "==> 4/5 Swift package"
swift_build() {
    swift build --package-path "$PACKAGE" --scratch-path "$SWIFT_SCRATCH" -c release --arch arm64 "$@"
}
BIN="$(swift_build --show-bin-path)/$EXECUTABLE"
# SwiftPM does not see a new Rust archive: remove the old binary so that it links again.
if [[ -f "$BIN" && "$LIB_DIR/libopenuu_core.a" -nt "$BIN" ]]; then rm "$BIN"; fi
swift_build
[[ -x "$BIN" ]] || { echo "error: $BIN was not made." >&2; exit 1; }

echo "==> 5/5 App bundle"
APP="$OUT/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXECUTABLE"
cp "$SRC/LICENSE" "$APP/Contents/Resources/OpenUU-LICENSE.txt"
PIN="$(git -C "$SRC" rev-parse --short HEAD) ($VERSION)"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$(date -u +%Y%m%d%H%M)</string>
    <key>OpenUUCommit</key>
    <string>$PIN</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>$APP_NAME shares windows of this Mac with your devices on the local network.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_openuu._udp</string>
    </array>
    <key>NSScreenCaptureUsageDescription</key>
    <string>$APP_NAME records the windows that you share, and nothing else.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>$APP_NAME sends the sound of the shared apps to the connected device.</string>
</dict>
</plist>
EOF
plutil -lint "$APP/Contents/Info.plist" >/dev/null

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --options runtime --identifier "$BUNDLE_ID" --sign - "$APP"
    echo "    Signed ad hoc: macOS asks for the permissions again after each build."
else
    # Hardened runtime and a secure timestamp: what the notary service needs (release.sh).
    codesign --force --options runtime --timestamp --identifier "$BUNDLE_ID" --sign "$SIGN_IDENTITY" "$APP"
fi

echo "==> Done: $APP"
echo "    Open it, give Screen Recording and Accessibility, then run bismon/window-host/check-network.sh."
