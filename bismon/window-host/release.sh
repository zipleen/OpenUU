#!/usr/bin/env bash
# Makes the release disk image of Bismon Window Host: builds the app, signs it with your Developer ID, has Apple
# notarize the app and then the disk image, and staples both tickets (so the app also opens on a Mac that is offline).
#
# Needs, on the Mac that runs it, a "Developer ID Application" certificate and a stored notary login. Once (you type
# the app-specific password; it goes to your Keychain, never into this repository):
#   xcrun notarytool store-credentials bismon-window-host --apple-id <your Apple ID> --team-id <your team id>
# Then, from the root of this repository:
#   bismon/window-host/release.sh
# SIGN_IDENTITY chooses a certificate (default: the first Developer ID Application one). NOTARY_PROFILE names another
# stored login. Result: build/Bismon-Window-Host-<version>.dmg
# Commit first: build.sh builds the committed tree (HEAD), not the working tree.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
# Not build/: a release must not replace a development build that runs, and signing on a shared folder can fail.
OUT="${OUT:-$HOME/Library/Caches/bismon-openuu/window-host/release}"
PROFILE="${NOTARY_PROFILE:-bismon-window-host}"
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null |
        sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi
case "$SIGN_IDENTITY" in
    "Developer ID Application:"*) ;;
    *) echo "No \"Developer ID Application\" certificate. Notarization needs one. This Mac has:" >&2
       security find-identity -v -p codesigning >&2
       exit 2 ;;
esac
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null; then
    echo "The notary login \"$PROFILE\" does not work. Store it (see the first lines of this script)." >&2
    exit 2
fi
[[ -z "$(git -C "$ROOT" status --porcelain)" ]] || echo "warning: uncommitted changes are not in the build (HEAD only)." >&2

mkdir -p "$OUT"
# Sends $1 to Apple and waits. Stops the script unless Apple accepts it.
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait | tee "$OUT/notary.log"
    if ! grep -q "status: Accepted" "$OUT/notary.log"; then
        echo "Apple did not accept $1. Why: xcrun notarytool log <id above> --keychain-profile $PROFILE" >&2
        exit 1
    fi
}

SIGN_IDENTITY="$SIGN_IDENTITY" OUT="$OUT" "$HERE/build.sh"
APP_NAME="$(sed -n 's/^ *static let name = "\(.*\)"$/\1/p' "$HERE/Sources/BismonWindowHost/AppIdentity.swift" | head -1)"
APP="$OUT/$APP_NAME.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "== notarize the app"
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
notarize "$OUT/notarize.zip"
rm -f "$OUT/notarize.zip"
xcrun stapler staple "$APP"

echo "== disk image"
STAGE="$(mktemp -d "$OUT/dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/root"
ditto "$APP" "$STAGE/root/$APP_NAME.app"
ln -s /Applications "$STAGE/root/Applications"
DMG="$OUT/${APP_NAME// /-}-$VERSION.dmg"
hdiutil create -quiet -volname "$APP_NAME" -fs HFS+ -format UDZO -ov -srcfolder "$STAGE/root" "$DMG"
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
hdiutil verify -quiet "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

echo "== check"
xcrun stapler validate "$DMG"
spctl --assess --type execute --verbose "$APP"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
mkdir -p "$ROOT/build"
cp -f "$DMG" "$ROOT/build/"
echo "release: $ROOT/build/$(basename "$DMG")"
shasum -a 256 "$ROOT/build/$(basename "$DMG")"
