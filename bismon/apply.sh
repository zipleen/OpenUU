#!/usr/bin/env bash
# Applies the patches in bismon/patches to a copy of OpenUU, in name order. Run it before a build.
#
#   bismon/apply.sh [DIR]    DIR = the OpenUU tree to patch (default: the root of this repository).
#
# Safe to run again: a patch that is already applied is skipped. A patch that does not apply stops the script.
# The patches change crates/openuu-core and apps/macos. Nothing in bismon/ is ever changed by upstream.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$(cd "${1:-$HERE/..}" && pwd)"
ERR="$(mktemp)"; trap 'rm -f "$ERR"' EXIT
for p in "$HERE"/patches/*.patch; do
    name="$(basename "$p")"
    if git -C "$DIR" apply --reverse --check "$p" 2>/dev/null; then
        echo "  $name: already applied"
    elif git -C "$DIR" apply --check "$p" 2>"$ERR"; then
        git -C "$DIR" apply "$p"
        echo "  $name: applied"
    else
        echo "PATCH $name DOES NOT APPLY in $DIR:" >&2
        cat "$ERR" >&2
        exit 1
    fi
done
