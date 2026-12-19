# `CROS_*` environment reference

Precedence: environment > `~/.config/cros/*.conf` > `/etc/cros/features.conf`
(see `data/features.conf` for the shipped defaults).

## Launcher (`cros-shell`)

| Variable | Default | Meaning |
|---|---|---|
| `CROS_CHROME` | `/usr/lib/cros-shell/chrome` | chrome binary |
| `CROS_OZONE_PLATFORM` | `drm` | `drm`, `wayland` (nested), or `auto` |
| `CROS_SHELL_ONLY` | `1` | `--ash-shell-only`, no built-in browser window |
| `CROS_ENABLE_LOCAL_ACCOUNTS` | `1` | machine users as local accounts |
| `CROS_DISABLE_ARC_FEATURES` | `1` | Android runtime stays off |
| `CROS_USE_FLOSS_STUBS` | `1` | stub Bluetooth stack |
| `CROS_LOGIN_MANAGER` | `1` | pass `--login-manager` |
| `CROS_DISABLE_SYNC` | `1` | pass `--disable-sync` |
| `CROS_USER_DATA_DIR` | `$XDG_DATA_HOME/cros/cros-shell` | chrome profile dir |
| `CROS_DISABLE_SANDBOX` | `0` | `--no-sandbox --disable-gpu-sandbox` (tests only) |
| `CROS_EXPOSE_SYSTEM_VOLUMES` | `0` | show `/`, `/home`, … in Files |
| `CROS_SOFTWARE_RENDERING` | `0` | SwiftShader flags (session sets this) |
| `CROS_ASH_HOST_WINDOW_BOUNDS` | unset | e.g. `1366x768` (nested) |
| `CROS_DEFAULT_WALLPAPER` | unset | path, must be readable |
| `CROS_ENABLE_FEATURES` | unset | appended to `--enable-features` (default `AudioFocusEnforcement,LibinputHandleTouchpad`) |
| `CROS_DISABLE_FEATURES` | unset | passed as `--disable-features` |
| `CROS_CHROME_EXTRA_FLAGS` | unset | appended last, space separated |
| `CROS_SHELL_DRY_RUN` | `0` | print `chrome_command=`, start nothing |

## Session (`cros-session`)

| Variable | Default | Meaning |
|---|---|---|
| `CROS_SHELL_BIN` | `/usr/bin/cros-shell` | launcher to run |
| `CROS_FIRST_BOOT` | `0` | `1` shows the full OOBE (distro first boot); else skip to session |
| `CROS_LOGIN_USER` | `$USER@local.cros` | local account started directly (skip mode) |
| `CROS_SESSION_DRY_RUN` | `0` | print the session plan, start nothing |
| `CROS_SESSION_ON_EXIT` | `restart` | `exit` runs chrome once (tests, kiosks) |
| `CROS_RESTART_DELAY` | `1` | seconds between restarts |
| `CROS_FAST_RESTART_WINDOW` | `60` | crash-loop window (seconds) |
| `CROS_MAX_FAST_RESTARTS` | `5` | give up after this many quick exits |
| `CROS_HELPERS` | `auto` | `auto`, `1` (always), `0` (never start here) |
| `CROS_HELPERS_MANAGED` | `0` | `1` = a manager supervises the helpers |
| `CROS_HELPERS_RUN_BIN` | `cros-helpers-run` | helper supervisor (by name) |
| `CROS_XWAYLAND` | `auto` | `0` disables the X11 bridge |
| `CROS_X11_DISPLAY` | auto-picked | display for the bridge |
| `CROS_EXO_SOCKET_TIMEOUT` | `30` | exo wait (seconds); `0` = start at once |
| `CROS_THEME` | `1` | session-scoped theme; `0` disables |
| `CROS_THEME_MODE` | `light` | `light` or `dark` |
| `CROS_QT_PLATFORMTHEME` | `gtk3` | Qt follows GTK; `kvantum` if configured |
| `CROS_PORTAL` | `auto` | start `xdg-desktop-portal`; `0` disables |
| `CROS_PORTAL_BIN` | auto | portal binary (PATH, then `/usr/libexec`) |
| `CROS_ASH_POLKIT_AGENT` | `1` | Ash answers polkit itself; `0` = external |
| `CROS_POLKIT_AGENT` | `auto` | name one, or `0` for none |
| `CROS_DRI_DIR` | `/dev/dri` | render-node preflight dir |
| `CROS_ALLOW_SOFTWARE_RENDERER` | `1` | `0` refuses without a GPU |
| `CROS_FORCE_SOFTWARE_RENDERING` | `0` | `1` forces SwiftShader with a GPU |
| `CROS_LOG_DIR` | `$XDG_STATE_HOME/cros` | session logs |
| `CROS_XDG_DIR` | `/usr/share/cros/xdg` | static config overlay |
| `CROS_XRESOURCES` | `/usr/share/cros/Xresources` | X11 app defaults |
| `CROS_FEATURES_CONF` | `/etc/cros/features.conf` | system features file |
| `CROS_USER_CONF_DIR` | `$XDG_CONFIG_HOME/cros` | user conf dir |

## Nested development (`cros-nested`)

```sh
CROS_ASH_HOST_WINDOW_BOUNDS=1366x768 CROS_DISABLE_SANDBOX=1 cros-nested
```

`cros-nested` supervises `cros-session` (`CROS_SESSION_BIN`) under a private
system bus (`CROS_NESTED_BUS_NAME`, default `cros-system-bus`) and defaults
ozone to wayland; `CROS_NESTED_DRY_RUN=1` prints the plan. Plain
`cros-session` also works nested where a system bus already exists:

```sh
CROS_OZONE_PLATFORM=wayland CROS_ASH_HOST_WINDOW_BOUNDS=1366x768 \
  CROS_DISABLE_SANDBOX=1 cros-session
```

With no usable render node the session adds the SwiftShader flags
automatically; the same build runs on DRM with no extra configuration.
