#!/usr/bin/env bash
# Prints the version of this build: the upstream version plus our own counter, for example 0.12.3-bismon.1.
# The upstream version is the file VERSION. Our counter is bismon/RELEASE (reset to 1 on each new upstream version).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
echo "$(tr -d '[:space:]' < "$HERE/../VERSION")-bismon.$(tr -d '[:space:]' < "$HERE/RELEASE")"
