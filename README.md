# cros-session

Cros Wayland session: Ash runs as the desktop compositor on DRM/libseat,
with no host compositor underneath. Software-GL fallback covers GPU-less
machines, `xwayland-satellite` covers X11 apps, and the Cros helpers start
as session children when no service manager supervises them.

- `bin/cros-session`: session wrapper (env, preflight, companions, restart).
- `bin/cros-shell`: chrome launcher (flags, local accounts, shell-only).
- `bin/cros-open-url`, `bin/cros-open-folder`: URL/folder openers.
- `unlock/`: lock-screen password check over PAM (`cros-lock` service).
- `data/`: wayland session entry, portals, mime, PAM, features file.
- `services/`: systemd target, dinit and runit user-service examples.
- `themes/`: bundled CrosJelly/CrosIcons generators (neo-lacros import).
- `docs/`: service integration, env reference, manual pilot checks.

General docs live in the `cros-docs` repo (`../cros-docs`).

> Aviso: o MVP congela o Chromium no pin de origem
> (`160.0.8177.0`), sem fixes de segurança automáticos do upstream.

Tests: `sh tests/test_session.sh` (POSIX sh, no deps). Build:
`meson setup build && ninja -C build` (PAM + Python 3; icons need
`-Dchromium-src=/path/to/chromium/src`).
