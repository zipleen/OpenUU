#!/usr/bin/env bash
# Moves this fork to a newer upstream release and tells you whether our patches still apply.
#
#   bismon/upgrade.sh check [TAG]   Fetch upstream and test the patches on TAG (default: the newest vX.Y.Z tag) in a
#                                   temporary worktree. Changes nothing in this checkout.
#   bismon/upgrade.sh merge [TAG]   The same test, then merge TAG into the current branch (it must be `bismon`).
#                                   Upstream never touches bismon/, so the merge has no conflicts.
#
# After a merge: update bismon/RELEASE, run bismon/version.sh, tag, push (by hand). See bismon/UPGRADING.md.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$ROOT"
cmd="${1:-check}"; tag="${2:-}"

git remote get-url upstream >/dev/null 2>&1 || git remote add upstream https://github.com/onekb/OpenUU.git
git fetch -q upstream --tags
if [[ -z "$tag" ]]; then
    tag="$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1)"
fi
git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "no tag $tag in upstream" >&2; exit 1; }
echo "Upstream target: $tag ($(git rev-parse --short "$tag"))"

WT="$(mktemp -d)"
cleanup() { git worktree remove --force "$WT" 2>/dev/null || true; rm -rf "$WT"; }
trap cleanup EXIT
git worktree add -q --detach "$WT" "$tag"
if "$HERE/apply.sh" "$WT"; then
    echo "All patches apply on $tag."
else
    echo "Some patch does not apply on $tag. Port it (see bismon/UPGRADING.md), then run this again." >&2
    exit 1
fi

if [[ "$cmd" == "merge" ]]; then
    [[ "$(git rev-parse --abbrev-ref HEAD)" == "bismon" ]] || { echo "switch to the branch bismon first" >&2; exit 1; }
    [[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo "the working tree has changes; commit them first" >&2; exit 1; }
    git merge --no-edit "$tag"
    echo "Merged $tag. Next: edit bismon/RELEASE, run bismon/version.sh, commit, tag, push."
fi
