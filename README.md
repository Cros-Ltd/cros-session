# cros-session

The Cros Wayland session: Ash runs as the desktop compositor on
DRM/libseat with no host compositor underneath, `xwayland-satellite`
covers X11 apps, and the Cros helpers start as session children when no
service manager supervises them. Includes `cros-nested` for nested
dev/test runs (private runtime dir, own PipeWire — never the host's).

**Status: alpha.** Frozen Chromium pin `160.0.8177.0`, no automatic
upstream security fixes; see the
[roadmap](https://github.com/Cros-Ltd/cros-docs/blob/main/ROADMAP.md).

- Install: [cros-docs install guides](https://github.com/Cros-Ltd/cros-docs/blob/main/install/sistema-minimo.md)
- Contribute: [CONTRIBUTING.md](CONTRIBUTING.md) ·
  tests: `sh tests/test_session.sh` · build: `meson setup build`

Themes (CrosJelly/CrosIcons generators) are imported from neo-lacros by
Shadichy (BSD-3-Clause); session work builds on AuraDE (https://github.com/Cam396/aurade).
See `NOTICE` and `themes/NOTICE`.
