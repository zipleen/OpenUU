# Bismon Window Host

A small Mac menu bar app that shares single windows of this Mac with **Bismon** on a Mac or iPad. In Bismon you pick a
window, and it opens in its own Bismon window: you see it, type in it, click, scroll, drop files on it and use its
menus.

It is the host part of [OpenUU](https://github.com/onekb/OpenUU) (MIT licence) with the changes in `../patches`, and
nothing of OpenUU's internet code.

## What it does, and does not do

- Shares the windows that you open from Bismon: picture (H.264 or HEVC), sound, keyboard, mouse, clipboard and file drops.
- Accepts devices on internal networks only: private IPv4 on any subnet, a tailnet or WireGuard network
  (100.64.0.0/10), link-local addresses and IPv6 unique local addresses. It refuses public addresses.
  **Allowed networks** in the panel shows this list. You can make it shorter, for example only `192.168.2.0/24` and
  `192.168.3.0/24`, but a public network can not be added.
- Finds devices with mDNS (Bonjour) on the local network.
- Makes no other connections: no relay, no STUN, no hole punching, no Tailscale plug-in, no UPnP, no update check,
  no calls to OpenUU's servers. `check-network.sh` records every socket of the running app to prove it.
- Asks on this Mac before a new device connects, also when its password is right. The device gets nothing, and is not
  trusted, until you click Allow (within 2 minutes). On by default; **Ask before a new device connects** turns it off.
- A new device needs the password that the app shows. Bismon confirms the host's fingerprint before it sends the password.

## Who tried to connect, and the log

**Recent logins** in the panel shows the last devices: address, name, time, and what happened (connected, wrong password,
refused because of its network, and so on). Equal attempts within a minute are counted as one.

**Open Log** opens `~/Library/Logs/Bismon Window Host/host.log`: logins, starts, stops and warnings. It has no passwords,
window titles or file names. It starts again at 1 MB and keeps one older file. The system log has more detail:

```bash
log stream --predicate 'subsystem == "app.bismon.windowhost"' --level debug
```

## Closing menus

When a menu or popover closes, macOS fades it out. The video has no transparency, so a fading menu showed in Bismon
as a white box for a moment. Bismon Window Host stops sending a menu's picture as soon as its fade starts, and tells
Bismon at once that the menu is closed (patch `0010`). The log shows `popover fade out win=...` each time.

To test: share Safari or Notes, open a context menu in Bismon, choose an item or press Escape. The menu goes away at
once, with no white box.

## Get it

Download `Bismon-Window-Host-<version>.dmg` from the releases of this repository, open it and drag the app to
Applications. The app is signed with a Developer ID and notarized.

Needs a Mac with Apple silicon and macOS 14 or later.

## Use it

1. Open the app. Its icon is in the menu bar.
2. Give it **Screen Recording** and **Accessibility** when macOS asks (System Settings → Privacy & Security). Without
   Accessibility it cannot type or click in the shared windows.
3. In Bismon: Servers → + → **Remote Windows (OpenUU)**. Enter the name or address of this Mac and the port (39481
   unless you changed it), then the password from the menu bar app.

## Build it

Needs Xcode (or its command line tools) and Rust ([rustup.rs](https://rustup.rs)).

```bash
bismon/window-host/build.sh
```

Run it from the root of this repository. It builds the **committed** tree (a git worktree of HEAD with
`bismon/patches` applied), so commit first. Output: `build/Bismon Window Host.app` (git-ignored). The intermediate
files stay in `~/Library/Caches/bismon-openuu`.

Without `SIGN_IDENTITY` the app is signed ad hoc, and macOS asks for the permissions again after each build. Set
`SIGN_IDENTITY` to an "Apple Development" or "Developer ID Application" identity to keep them.

## Make a release

Once, store the notary login (you type the app-specific password; it goes to your Keychain):

```bash
xcrun notarytool store-credentials bismon-window-host --apple-id <your Apple ID> --team-id <your team id>
```

Then:

```bash
bismon/window-host/release.sh
```

It finds your "Developer ID Application" certificate (or `SIGN_IDENTITY`), builds and signs the app (hardened
runtime, secure timestamp), has Apple notarize the app and then the disk image (the app and a link to Applications),
staples both, and prints the image's SHA-256. `NOTARY_PROFILE` names another stored login. Output:
`build/Bismon-Window-Host-<version>.dmg`. Increase `bismon/RELEASE` for each release of
the same OpenUU version; `bismon/version.sh` prints the version, for example `0.12.3-bismon.1`.

## Check the network

```bash
sudo bismon/window-host/check-network.sh
```

Connect from Bismon and share a window while it runs (120 s). It fails on any TCP socket and on any peer that is not
on an internal network. Without `sudo` it uses `lsof` only, which can miss short sockets.

## The stripped OpenUU app (tests only)

The full OpenUU app (client and host) with the same patches, not published:

```bash
bismon/build-openuu.sh
```

Output: `build/OpenUU.app`. To notarize it: `bismon/notarize.sh` (same certificate; notary login `openuu-bismon`,
or `NOTARY_PROFILE`).

## Update to a new OpenUU version

See `bismon/UPGRADING.md`.

## Licence

MIT, as OpenUU. The app bundle carries OpenUU's licence in `Contents/Resources/OpenUU-LICENSE.txt`.
