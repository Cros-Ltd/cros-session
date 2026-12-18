# Service-manager integration

`cros-session` starts from the display manager
(`/usr/share/wayland-sessions/cros.desktop`) on every init. Helper daemons
(`cros-helpers-run`, Task 5) start as plain session children whenever no
service manager supervises them, so OpenRC, s6 and bare setups work with
no unit files at all (`test_starts_helpers_without_manager`).

## The contract

Supervised setups set one marker so the session does not double-start:

- `CROS_HELPERS_MANAGED=1` (in `/etc/cros/features.conf`, a user conf, or
  the manager's own environment): helpers are supervised, skip them.
- Otherwise the session probes the bus for `org.cros.Power`; owned means
  supervised, anything else (or no `dbus-send`) means start children.

`cros-session` never shells out to a manager CLI; detection is the marker
plus the bus probe (`test_no_systemd_calls`).

## systemd

`services/systemd/cros-session.target` installs to the user unit dir as an
anchor: helper units attach with `WantedBy=cros-session.target`, and the
distro sets `CROS_HELPERS_MANAGED=1`. `data/50-cros-environment.conf`
documents the session environment for `environment.d`.

## dinit

`services/dinit/cros-session` is a user-service example (installed under
`$datadir/cros/services/`): display-manager logins need nothing, and on
turnstile systems the file goes to the user service directory when the
session itself should run supervised.

## runit (Void pilot)

The pilot path needs no runit service: tuigreet reads
`wayland-sessions/cros.desktop` and runs `cros-session` as the user with a
PAM session, and helpers start as session children. `services/runit/`
holds a user-service example for `runsvdir ~/service` setups; it must run
as the seat user, never as root. Kiosk seats use display-manager autologin,
not a system service (a system service has no PAM login session or seat).
