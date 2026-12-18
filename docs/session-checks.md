# Session checks (manual pilot list)

Run after installing a build, before reporting pilot results. Logs live in
`~/.local/state/cros/` (`ash.log`, `helpers.log`, `xdg-desktop-portal.log`,
`xwayland-satellite.log`); previous runs are kept as `.1`.

## Desktop

- [ ] Installed system boots straight into the user's session (no OOBE;
      full OOBE only with `CROS_FIRST_BOOT=1`).
- [ ] Shelf, launcher and overview open; desks and quick settings respond.
- [ ] Wi-Fi connects and the UI shows state; audio plays; battery shows;
      suspend and resume work; lock asks for the password and unlocks.

## Native apps

- [ ] One GTK4 app and one Qt6 app open as windows with shelf icons.
- [ ] One X11-only app (e.g. an old Qt5 app) opens via xwayland-satellite.
- [ ] Tray icon (SNI) and one notification from a native app both show.
- [ ] A Flatpak app installed on the machine shows up in the launcher.

## Cros Terminal check

- [ ] Open Terminal from the launcher: it shows a local `$SHELL` prompt
      (same user, home directory, `echo $SHELL` matches login shell).
- [ ] `htop` runs interactive and quits cleanly with `q`.
- [ ] `vim` renders, edits and saves a file (`vim /tmp/term-check.txt`).
- [ ] No nested ssh/agent warnings; `TERM` is set to a working value.

## Browser behaviour (shell-only default)

- [ ] No browser window opens or restores at login.
- [ ] "Cros Browser" is in the launcher and opens pages on request.
- [ ] A link clicked in a native app opens in the distro default browser.

## Numbers

- [ ] Idle RAM after 5 minutes (`free -m`), noted with the build id.
