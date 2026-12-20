# AGENTS.md: read this first (Bismon's part of this repository)

## What this repository is
- A fork of [onekb/OpenUU](https://github.com/onekb/OpenUU) (MIT), a young project that changes fast. We follow its
  releases and must be able to merge them **without conflicts**.
- Everything of ours is in `bismon/`. The one exception is the small `CLAUDE.md` in the root, which points here.
- The root `AGENTS.md` is upstream's: its version, release, website and bilingual rules are for OpenUU, not for our work.
- Bismon (the iPhone, iPad and Mac app, in the repository `shellhop`) is the client. It pins a commit of this fork in
  `Native/WindowHost/UPSTREAM.txt` and applies our patches.

## The two products
1. **Bismon Window Host** (`bismon/window-host/`): the one that matters, and the one we release. A menu bar app for the
   Mac, server only. It shares single windows with Bismon and makes no connection to the outside world.
2. **The stripped OpenUU app** (`bismon/build-openuu.sh`): client and server for the Mac with the same patches.
   Unsupported, for tests only.

## Rules
- Never edit a file outside `bismon/` and commit it. A change to upstream code is a patch in `bismon/patches/`, with one
  subject for each patch. The patches may need a repair at each upstream release; keep them small.
- Before you write a patch, check whether upstream does it already, and whether an existing patch is the right place.
- Prefer our own Swift in `window-host/` to a patch. Patch the core only for what Swift can not do.
- No packet leaves the internal networks. No server name is built in. No secret goes to a file, a log or a command line.
- Who may connect is decided in two places: patch 0004 (the widest rule, in the core) and `LoginGuard.swift` (the user's
  list and the question for a new device, through patch 0011). Upstream's `physical_lan` only means "same subnet, no
  VPN". Never use it to refuse a device: it is false for a VLAN and for WireGuard.
- Write docs in short, simple English. Update `UPGRADING.md` and `window-host/README.md` with each change.
- Work on the branch `bismon`. `main` only mirrors upstream. Push, tag and release only when the owner asks.

## Where to read more
- `UPGRADING.md`: each patch, the upgrade to a new release, how to change a patch.
- `window-host/README.md`: what the app does, build, release, network check, logs.

## Build and test
`window-host/build.sh` builds the **committed** tree, so commit first. Tests:
- Our Swift rules: `swift test --filter NetworkRulesTests` in `window-host/` (after one `build.sh`, with
  `OPENUU_CORE_LIB_DIR=~/Library/Caches/bismon-openuu/window-host/lib`).
- The login rules of the core: in a patched tree, `cargo test -p openuu-core --test login_policy`.
- Upstream's own tests (`--lib`) do not compile with the stand-in crates of patch 0007. Leave that patch out to run them.
