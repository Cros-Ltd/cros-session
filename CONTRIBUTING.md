# Contributing to cros-session

`cros-session` is the Cros Wayland session: `cros-session` (wrapper),
`cros-shell` (Chrome launcher), `cros-nested` (dev/test nested entry),
unlock helper, session data (desktop entry, portals config, PAM, features),
service examples (systemd/runit/dinit), and the CrosJelly/CrosIcons themes.

General rules (commit style, DCO, gates, ground rules) are at the bottom of
this file. Product documentation lives in
[cros-docs](https://github.com/Cros-Ltd/cros-docs).

## Set up

```sh
meson setup build
ninja -C build
sh tests/test_session.sh
```

Requirements: meson, ninja, Python 3, PAM headers. Icon generation
additionally needs a Chromium source tree (`-Dchromium-src=/path/to/src`);
without it the build skips icons.

## Tests

- `sh tests/test_session.sh` — POSIX sh suite, no extra deps (stubbed
  session/nested environment tests). Must stay green.
- For live changes, run a nested smoke: headless weston (or your host
  compositor) + `cros-nested` with a private runtime dir. The proven env
  scrubs the host session bus and forces software rendering:

```sh
env -u DBUS_SESSION_BUS_ADDRESS CROS_FORCE_SOFTWARE_RENDERING=1 \
  CROS_DISABLE_SANDBOX=1 CROS_ASH_HOST_WINDOW_BOUNDS=1366x768 \
  CROS_SESSION_ON_EXIT=exit cros-nested
```

Never run nested tests against the host runtime dir's audio: the private
runtime default exists because a test once muted the host desktop.


## Commit style and DCO

One logical change per commit. Prefix with the area, imperative mood, no
period at the end:

```
session: resolve XDG user dirs, pin stock Files UI
patch: fix shelf matching for X11 windows
void: cros rev _9 (refresh tarball checksum)
docs: add Fedora install guide
```

Sign off every commit with the Developer Certificate of Origin:

```
git commit -s
Signed-off-by: Your Name <you@example.com>
```

Use a real name and an email you control (GitHub noreply addresses are fine).
Unsigned commits will be asked to be resent.

## Brand and attribution gates

Cros keeps upstream attribution visible and product naming clean:

- `cros-docs/tools/brand-gate.sh <path>` must pass for your paths.
- `cros-docs/tools/check-attribution.sh <repo>` must pass: LICENSE stays, and
  NOTICE keeps the AuraDE credit (https://github.com/Cam396/aurade).
- Third-party code keeps its original license and NOTICE entries. BSD-3 code
  may be reused with attribution; GPL code from other projects is read as
  design reference only and must not be copied into Cros (all Cros repos are
  BSD-3-Clause).

## Ground rules (all repos)

- Cros is a Linux desktop for any PC. It does not choose, recommend, or ship
  a browser: links and files open with the distro default app (xdg-open /
  mimeapps, never named in Cros docs or UI).
- There is no app store in Cros, not even a shortcut to the distro store.
- Widevine, proprietary codecs and similar are the distro's job; Cros does
  not embed or download proprietary CDM/codecs.
- Integration with the host system uses generic Linux standards (D-Bus,
  logind/elogind, NetworkManager, PipeWire, PAM `include login`). Distro
  specifics only when unavoidable, documented in cros-docs.
- Session/container tests must use a private runtime dir
  (`cros-nested` default) with their own PipeWire — never touch the host
  `/run/user/1000` audio stack.
- Never commit secrets, tokens, passwords, private IPs, personal hostnames,
  or personal home paths.
- Product language: Cros users are Linux desktop users. "Chromebook" refers
  only to real Chromebook hardware (e.g. a de-Googled Chromebook used as a
  test machine), never to Cros itself or its users.
