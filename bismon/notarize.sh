#!/usr/bin/env bash
# Signs the stripped OpenUU app (bismon/build-openuu.sh) with your Developer ID and the hardened runtime, has Apple
# notarize it, and staples the ticket. For tests on other Macs only: this app is not published.
#
# Needs, on the Mac that runs it, a "Developer ID Application" certificate and a stored notary login. Once (you type
# the app-specific password; it goes to your Keychain, never into this repository):
#   xcrun notarytool store-credentials openuu-bismon --apple-id <your Apple ID> --team-id <your team id>
# Then, from the root of this repository:
#   bismon/notarize.sh [APP]      APP default: build/OpenUU.app
# SIGN_IDENTITY chooses a certificate (default: the first Developer ID Application one). NOTARY_PROFILE names another
# stored login. The notarized app replaces APP.
#
# Why a script: upstream's scripts/build-macos.sh signs without the hardened runtime and without a secure timestamp, and
# Apple's notary service refuses such an app. This script only re-signs the finished bundle, so no upstream file changes.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="${1:-$HERE/../build/OpenUU.app}"
[[ -d "$APP" ]] || { echo "No app at $APP. Build it first: bismon/build-openuu.sh" >&2; exit 1; }
PROFILE="${NOTARY_PROFILE:-openuu-bismon}"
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

# Work on a copy outside the repository: signing on a shared folder can fail.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/openuu-notarize.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
COPY="$WORK/$(basename "$APP")"
ditto "$APP" "$COPY"

echo "== sign with: $SIGN_IDENTITY"
# Nested code first (helpers, plug-ins, frameworks), then the app. Hardened runtime and a secure timestamp.
while IFS= read -r nested; do
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$nested"
done < <(find "$COPY/Contents" \( -name '*.dylib' -o -path '*/Contents/Helpers/*' \) -type f -o -name '*.framework' -type d 2>/dev/null | sort -r)
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$COPY"
codesign --verify --deep --strict --verbose=2 "$COPY"

echo "== notarize"
ditto -c -k --keepParent "$COPY" "$WORK/notarize.zip"
xcrun notarytool submit "$WORK/notarize.zip" --keychain-profile "$PROFILE" --wait | tee "$WORK/notary.log"
if ! grep -q "status: Accepted" "$WORK/notary.log"; then
    echo "Apple did not accept the app. Why: xcrun notarytool log <id above> --keychain-profile $PROFILE" >&2
    exit 1
fi
xcrun stapler staple "$COPY"
spctl --assess --type execute --verbose "$COPY"

rm -rf "$APP"
ditto "$COPY" "$APP"
echo "notarized: $APP"
