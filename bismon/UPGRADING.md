# Bismon changes to OpenUU, and how to upgrade

This is a fork of [onekb/OpenUU](https://github.com/onekb/OpenUU) (MIT). It exists to make a **local network only** window
host for Bismon. Everything we add is in this folder, `bismon/`. Upstream never uses that name, so upstream can change any
other file without a conflict.

## What is here
- `patches/` : the changes to upstream files, as patch files. Strip or restrict calls to the outside, and keep secrets out of files. No other new features. Bug fixes are not patches here: they go upstream as pull requests.
  1. `0001` the host does not make a WAN endpoint.
  2. `0002` no Tailscale plugin.
  3. `0003` no default relay, coordination, STUN or update servers.
  4. `0004` the host ignores any peer without an internal address (see below).
  5. `0005` the device identity (private keys) goes through callbacks to the app (the Keychain), never to a file. The app
     installs the store; without one the core works as before.
  6. `0006` the macOS app does not call the internet: update check and download, community feed, Tailscale download (one
     switch, `LanOnly.enabled`, in a new file).
  7. `0007` the root `Cargo.toml` replaces `iroh`, `str0m`, `reqwest` and `libadb` with the stand-ins in `stubs/`. They
     have the same names and types but open no connection (iroh discovery and relays, WebRTC, HTTPS, Android). Cargo
     rewrites `Cargo.lock` at the first build; the lock change is not a patch, so it never conflicts.
  8. `0008` the macOS app has no default coordination or relay server, no relay token, and no public fallback; the update
     and feed URLs are empty.
  9. `0009` text typed from Bismon never carries the Fn (Globe) key.
  10. `0010` a closing menu or popover leaves at once. macOS fades it out by lowering its window alpha (1 to 0 in about
     200 ms); H.264 has no alpha, so the client saw it turn white before it went. The capture engine reads the
     window's alpha for each popover frame and drops the frames once the alpha falls below the highest alpha seen;
     the manager then takes the popover out of the window list at once. A display fix, not a network change; a
     candidate for an upstream pull request.
  11. `0011` the app decides who may log in (`openuu_set_login_handler`). The core asks it about each address, and again
     after a right password, before it reads or trusts anything from that device. The app can answer later, so it can ask
     a person. Without a handler the core works as before. Also: a new address in a session is reported to the app.
- `stubs/` : the stand-in crates. When a new upstream release calls a method that a stand-in does not have, the build
  fails with "no method named ..."; add that method to the stand-in as a call that does nothing.
- `window-host/` : **Bismon Window Host**, the small menu bar app that is the server we release. It compiles upstream's
  host files (`apps/macos/Sources/OpenUUApp/Host`) with our own UI. `window-host/build.sh` makes a clean worktree of
  HEAD in `~/Library/Caches/bismon-openuu`, applies the patches there and builds the app (commit first).
  `window-host/check-network.sh` lists every connection the running app makes.
  `window-host/release.sh` makes a signed, notarized disk image; `window-host/README.md` describes the app.
- Who may connect (patch 0004): private IPv4 on any subnet, link-local, 100.64/10 (a tailnet, or WireGuard from
  Bismon), IPv6 unique local and link-local. Bismon Window Host can narrow this with the user's list (patch 0011). mDNS stays on, for discovery on the LAN.
- `apply.sh` : applies the patches to a tree. Run it before a build.
- `upgrade.sh` : fetches upstream, tests the patches on the new tag, and merges it.
- `notarize.sh` : signs the stripped OpenUU app (`build/OpenUU.app`) with the hardened runtime and notarizes it (finds
  your Developer ID; notary login `openuu-bismon` or `NOTARY_PROFILE`; not tested). Upstream's own script signs without the hardened runtime, so Apple would refuse it.
- `version.sh`, `RELEASE` : version = upstream version + `-bismon.N` (example `0.12.3-bismon.1`).

The branches: `main` only mirrors `upstream/main` (never commit there). `bismon` is the tag of an upstream release plus
the commits that add this folder. Release tags (`v0.12.3-bismon.1`) are made on `bismon`.

## Build
```
bismon/apply.sh            # patch the tree in place (safe to repeat)
cargo build --release -p openuu-core
```
macOS app: `bismon/build-openuu.sh` (a clean worktree with the patches, then upstream's `scripts/build-macos.sh`;
output `build/OpenUU.app`). It is client and host in one app, for tests only; the patches
remove its internet calls. Text in the app still names upstream servers (help text, the proxy-detection list in Link Check,
empty-field hints); that text makes no connection.

The Windows and Linux apps (`apps/windows`, `crates/openuu-linux`) still contain upstream's internet code. They are not
patched or tested. Do not ship them as "local network only".

## Upgrade to a new upstream release
```
bismon/upgrade.sh check            # newest vX.Y.Z tag; says whether the patches still apply
bismon/upgrade.sh merge            # the same, then merges the tag into bismon
```
Then set `bismon/RELEASE` to 1, run `bismon/version.sh`, commit, tag `v<version>`, and push by hand.

If a patch does not apply:
1. `git worktree add ../OpenUU-port <tag>` and go there.
2. `bismon/apply.sh .` applies the patches until the failing one. Edit the files by hand to give the same effect.
3. `git diff > bismon/patches/<name>.patch` for that patch (re-make each later patch the same way). Keep the names and order.
4. Run `bismon/upgrade.sh check` again.

## Change a patch
Apply all, edit `crates/openuu-core`, and write the diff back to the matching file in `patches/`. Keep one subject per patch.
Every change must keep these rules: no packet leaves the local network, no secret goes to a file, no server name is built in.
