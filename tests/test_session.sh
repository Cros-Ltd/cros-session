#!/bin/sh
# Tests for cros-session / cros-shell (POSIX sh, TAP output).
# Usage: sh tests/test_session.sh
# No bats, no root, no real chrome: stubs in a temp PATH.
set -u

REPO_ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
SESSION_BIN="$REPO_ROOT/bin/cros-session"
SHELL_BIN="$REPO_ROOT/bin/cros-shell"
SYS_PATH="$PATH"

PASS=0
FAIL=0
N=0

ok() {
  N=$((N + 1)); PASS=$((PASS + 1))
  printf 'ok %d - %s\n' "$N" "$1"
}

not_ok() {
  N=$((N + 1)); FAIL=$((FAIL + 1))
  printf 'not ok %d - %s\n' "$N" "$1"
  [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/# /'
}

# new_tmp <name>: prints fresh dir; caller must rm -rf it.
new_tmp() {
  mktemp -d "/tmp/cros-session-test-$1.XXXXXX"
}

# PATH with system tools but WITHOUT service managers (for helpers test).
# Links everything from the system bin dirs except systemctl/dinitctl/sv
# and any extra basenames passed after the dest dir.
fake_path_no_managers() {
  dest="$1"; shift
  mkdir -p "$dest/path"
  for d in /run/current-system/sw/bin /usr/bin /bin; do
    [ -d "$d" ] || continue
    for f in "$d"/*; do
      [ -e "$f" ] || continue
      b=$(basename -- "$f")
      case "$b" in
        systemctl|dinitctl|sv) continue ;;
      esac
      skip=0
      for x in "$@"; do
        if [ "$b" = "$x" ]; then skip=1; break; fi
      done
      [ "$skip" = 1 ] && continue
      [ -e "$dest/path/$b" ] || ln -s "$f" "$dest/path/$b"
    done
  done
  printf '%s' "$dest/path"
}

# stub_chrome <dir>: chrome stub recording args + interesting env, exit 0.
stub_chrome() {
  cat >"$1/chrome" <<'EOF'
#!/bin/sh
out="${CROS_STUB_OUT:?}"
{
  printf 'args:'; printf ' <%s>' "$@"; printf '\n'
  for v in CROS_HOST_APP_X11_DISPLAY DISPLAY WAYLAND_DISPLAY \
      XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP \
      GTK_THEME QT_QPA_PLATFORMTHEME XDG_CONFIG_DIRS XDG_DATA_DIRS \
      XKB_DEFAULT_LAYOUT XKB_DEFAULT_VARIANT \
      MOZ_ENABLE_WAYLAND QT_QPA_PLATFORM GDK_BACKEND SDL_VIDEODRIVER \
      _JAVA_AWT_WM_NONREPARENTING \
      DBUS_SESSION_BUS_ADDRESS; do
    eval "printf '%s=%s\n' \"$v\" \"\${$v-(unset)}\""
  done
} >"$out/chrome.env"
if [ -n "${CROS_STUB_SLEEP:-}" ]; then
  sleep "$CROS_STUB_SLEEP"
fi
exit 0
EOF
  chmod +x "$1/chrome"
}

# stub_recorder <dir> <name>: stub recording invocation, exit 0.
stub_recorder() {
  cat >"$1/$2" <<'EOF'
#!/bin/sh
out="${CROS_STUB_OUT:?}"
name=$(basename -- "$0")
{
  printf 'name=%s\n' "$name"
  printf 'args:'; printf ' <%s>' "$@"; printf '\n'
  for v in DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DBUS_SESSION_BUS_ADDRESS; do
    val=$(eval "printf '%s' \"\${$v-(unset)}\"")
    printf '%s=%s\n' "$v" "$val"
  done
} >"$out/$name.env"
exit 0
EOF
  chmod +x "$1/$2"
}

# stub_fail <dir> <name>: stub failing the test if ever called.
stub_fail() {
  cat >"$1/$2" <<EOF
#!/bin/sh
echo "CALLED: $2 \$*" >>"\${CROS_STUB_OUT:?}/$2.called"
exit 1
EOF
  chmod +x "$1/$2"
}

# base env for live runs: isolation, single-shot, quiet companions.
live_env() {
  # $1 = tmp dir
  unset CROS_SESSION_DRY_RUN CROS_OZONE_PLATFORM CROS_SHELL_ONLY CROS_XWAYLAND
  unset CROS_SHELL_DRY_RUN
  unset CROS_NESTED_DRY_RUN CROS_NESTED_BUS_NAME CROS_SESSION_BIN
  unset CROS_NESTED_PRIVATE_RUNTIME CROS_NESTED_PIPEWIRE
  unset CROS_NESTED_PIPEWIRE_TIMEOUT PIPEWIRE_REMOTE PIPEWIRE_RUNTIME_DIR
  unset PULSE_SERVER
  unset CROS_XWAYLAND_MAX_QUICK_RESTARTS
  unset MOZ_ENABLE_WAYLAND QT_QPA_PLATFORM GDK_BACKEND SDL_VIDEODRIVER
  unset _JAVA_AWT_WM_NONREPARENTING
  unset CROS_STUB_SLEEP
  unset EXO_WAYLAND_DISPLAY
  unset CROS_ASH_POLKIT_AGENT CROS_THEME_MODE CROS_EXO_SOCKET_TIMEOUT
  unset CROS_FIRST_BOOT CROS_LOGIN_USER CROS_LOGIN_MANAGER
  unset CROS_POLKIT_AGENT CROS_X11_DISPLAY XDG_DATA_DIRS WAYLAND_DISPLAY
  mkdir -p "$1/home" "$1/run" "$1/stub" "$1/x11sock" "$1/x11lock" "$1/log"
  chmod 700 "$1/run"
  stub_chrome "$1/stub"
  CROS_STUB_OUT="$1/stub"
  export CROS_STUB_OUT
  HOME="$1/home" XDG_RUNTIME_DIR="$1/run" XDG_CONFIG_HOME="$1/home/.config"
  XDG_DATA_HOME="$1/home/.local/share" XDG_STATE_HOME="$1/home/.local/state"
  DBUS_SESSION_BUS_ADDRESS="unix:path=$1/run/bus-fake"
  CROS_CHROME="$1/stub/chrome" CROS_SHELL_BIN="$SHELL_BIN"
  CROS_SESSION_ON_EXIT="exit" CROS_HELPERS="0" CROS_PORTAL="0"
  CROS_THEME="0" CROS_XWAYLAND="0" CROS_LOG_DIR="$1/log"
  CROS_X11_SOCKET_DIR="$1/x11sock" CROS_X11_LOCK_DIR="$1/x11lock"
  CROS_DRI_DIR="$1/dri" CROS_SYSFS_DRM="$1/sysdrm"
  CROS_FEATURES_CONF="$1/features.conf" CROS_USER_CONF_DIR="$1/userconf"
  CROS_XDG_DIR="$1/xdg" CROS_USER_DATA_DIR="$1/data"
  export HOME XDG_RUNTIME_DIR XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME
  export DBUS_SESSION_BUS_ADDRESS CROS_CHROME CROS_SHELL_BIN
  export CROS_SESSION_ON_EXIT CROS_HELPERS CROS_PORTAL CROS_THEME
  export CROS_XWAYLAND CROS_LOG_DIR CROS_X11_SOCKET_DIR CROS_X11_LOCK_DIR
  export CROS_DRI_DIR CROS_SYSFS_DRM CROS_FEATURES_CONF CROS_USER_CONF_DIR
  export CROS_XDG_DIR CROS_USER_DATA_DIR
  mkdir -p "$1/dri" "$1/sysdrm" "$1/userconf" "$1/xdg"
  PATH="$1/stub:/run/current-system/sw/bin:/usr/bin:/bin"
  export PATH
}

wait_for() {
  # $1 = file, waits up to ~5s
  i=0
  while [ ! -e "$1" ] && [ "$i" -lt 50 ]; do
    sleep 0.1; i=$((i + 1))
  done
  [ -e "$1" ]
}

test_software_fallback() {
  t=$(new_tmp sw)
  live_env "$t"
  # No render node in $CROS_DRI_DIR -> software GL flags reach chrome.
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_software_fallback" "session exited nonzero without GPU"
    rm -rf "$t"; return
  fi
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  for want in "--use-gl=angle" "--use-angle=swiftshader" \
      "--enable-unsafe-swiftshader"; do
    case "$args" in
      *"$want"*) : ;;
      *) not_ok "test_software_fallback" "missing $want: $args"; rm -rf "$t"; return ;;
    esac
  done
  # Usable render node -> no software flags.
  : >"$t/dri/renderD128"
  chmod 600 "$t/dri/renderD128"
  rm -f "$t/stub/chrome.env"
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_software_fallback" "session exited nonzero with GPU"
    rm -rf "$t"; return
  fi
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"swiftshader"*) not_ok "test_software_fallback" "swiftshader with GPU: $args" ;;
    *) ok "test_software_fallback" ;;
  esac
  rm -rf "$t"
}

test_shell_only_flag() {
  t=$(new_tmp shellonly)
  live_env "$t"
  # Default CROS_SHELL_ONLY=1 -> flag present end to end.
  unset CROS_SHELL_ONLY
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--ash-shell-only"*) : ;;
    *) not_ok "test_shell_only_flag" "default lacks --ash-shell-only: $args"; rm -rf "$t"; return ;;
  esac
  # Explicit 0 -> flag absent.
  CROS_SHELL_ONLY=0; export CROS_SHELL_ONLY
  rm -f "$t/stub/chrome.env"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--ash-shell-only"*) not_ok "test_shell_only_flag" "flag present with CROS_SHELL_ONLY=0" ;;
    *) ok "test_shell_only_flag" ;;
  esac
  rm -rf "$t"
}

test_launcher_flags() {
  t=$(new_tmp flags)
  live_env "$t"
  # Login-mode flags: the default (installed) mode starts the local session
  # directly, covered by test_oobe_skipped_on_installed_system.
  CROS_FIRST_BOOT=1; export CROS_FIRST_BOOT
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  for want in "--login-manager" "--cros-enable-local-accounts" \
      "--disable-first-run-ui" "--cros-disable-arc-features" \
      "--cros-use-floss-stubs" "--enable-wayland-server" \
      "LibinputHandleTouchpad"; do
    case "$args" in
      *"$want"*) : ;;
      *) not_ok "test_launcher_flags" "missing $want: $args"; rm -rf "$t"; return ;;
    esac
  done
  case "$args" in
    *"--ozone-platform=drm"*) ok "test_launcher_flags" ;;
    *) not_ok "test_launcher_flags" "ozone default not drm: $args" ;;
  esac
  rm -rf "$t"
}

test_nested_wayland() {
  t=$(new_tmp nested)
  live_env "$t"
  CROS_OZONE_PLATFORM="wayland"; export CROS_OZONE_PLATFORM
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--ozone-platform=wayland"*) ok "test_nested_wayland" ;;
    *) not_ok "test_nested_wayland" "nested ozone not wayland: $args" ;;
  esac
  rm -rf "$t"
}

test_features_conf() {
  t=$(new_tmp features)
  live_env "$t"
  printf 'CROS_SHELL_ONLY=0\n' >"$t/features.conf"
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"shell_only=0"*) : ;;
    *) not_ok "test_features_conf" "system features.conf ignored: $out"; rm -rf "$t"; return ;;
  esac
  # User conf wins over system conf.
  printf 'CROS_SHELL_ONLY=1\n' >"$t/userconf/session.conf"
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"shell_only=1"*) ok "test_features_conf" ;;
    *) not_ok "test_features_conf" "user conf did not override: $out" ;;
  esac
  rm -rf "$t"
}

test_xwayland_started() {
  t=$(new_tmp xwayland)
  live_env "$t"
  stub_recorder "$t/stub" "xwayland-satellite"
  # Chrome outlives the satellite startup: the supervisor wins that race
  # in every real run, but an instant chrome stub would usually beat it
  # to the session teardown.
  CROS_STUB_SLEEP=1; export CROS_STUB_SLEEP
  CROS_XWAYLAND="auto"; export CROS_XWAYLAND
  CROS_EXO_SOCKET_TIMEOUT="0"; export CROS_EXO_SOCKET_TIMEOUT
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_xwayland_started" "session exited nonzero"
    rm -rf "$t"; return
  fi
  if ! wait_for "$t/stub/xwayland-satellite.env"; then
    not_ok "test_xwayland_started" "satellite never started"
    rm -rf "$t"; return
  fi
  sat_disp=$(sed -n 's/^DISPLAY=//p' "$t/stub/xwayland-satellite.env")
  sat_wl=$(sed -n 's/^WAYLAND_DISPLAY=//p' "$t/stub/xwayland-satellite.env")
  sat_args=$(sed -n '2p' "$t/stub/xwayland-satellite.env")
  wait_for "$t/stub/chrome.env" || true
  app_disp=$(sed -n 's/^CROS_HOST_APP_X11_DISPLAY=//p' "$t/stub/chrome.env")
  if [ -z "$sat_disp" ] || [ "$sat_disp" = "(unset)" ]; then
    not_ok "test_xwayland_started" "no DISPLAY for satellite"
  elif [ "$sat_wl" != "exo-wayland-0" ]; then
    not_ok "test_xwayland_started" "satellite WAYLAND_DISPLAY=$sat_wl"
  elif [ "$app_disp" != "$sat_disp" ]; then
    not_ok "test_xwayland_started" "chrome display $app_disp != $sat_disp"
  else
    case "$sat_args" in
      *"$sat_disp"*) ok "test_xwayland_started" ;;
      *) not_ok "test_xwayland_started" "satellite args lack display: $sat_args" ;;
    esac
  fi
  rm -rf "$t"
}

test_xwayland_absent_boots() {
  t=$(new_tmp noxw)
  live_env "$t"
  CROS_XWAYLAND="auto"; export CROS_XWAYLAND
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_xwayland_absent_boots" "session failed without satellite"
    rm -rf "$t"; return
  fi
  wait_for "$t/stub/chrome.env" || true
  app_disp=$(sed -n 's/^CROS_HOST_APP_X11_DISPLAY=//p' "$t/stub/chrome.env" 2>/dev/null)
  if [ -z "$app_disp" ] || [ "$app_disp" = "(unset)" ]; then
    ok "test_xwayland_absent_boots"
  else
    not_ok "test_xwayland_absent_boots" "display set without satellite: $app_disp"
  fi
  rm -rf "$t"
}

test_no_weston() {
  t=$(new_tmp weston)
  live_env "$t"
  stub_fail "$t/stub" "weston"
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  sh "$SESSION_BIN" >/dev/null 2>&1
  CROS_SESSION_DRY_RUN=0; export CROS_SESSION_DRY_RUN
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -e "$t/stub/weston.called" ]; then
    not_ok "test_no_weston" "$(cat "$t/stub/weston.called")"
  else
    ok "test_no_weston"
  fi
  rm -rf "$t"
}

test_no_systemd_calls() {
  t=$(new_tmp nosysd)
  live_env "$t"
  stub_fail "$t/stub" "systemctl"
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  sh "$SESSION_BIN" >/dev/null 2>&1
  CROS_SESSION_DRY_RUN=0; export CROS_SESSION_DRY_RUN
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -e "$t/stub/systemctl.called" ]; then
    not_ok "test_no_systemd_calls" "$(cat "$t/stub/systemctl.called")"
    rm -rf "$t"; return
  fi
  if grep -rn 'systemctl' "$REPO_ROOT/bin" 2>/dev/null; then
    not_ok "test_no_systemd_calls" "systemctl referenced in bin/"
  else
    ok "test_no_systemd_calls"
  fi
  rm -rf "$t"
}

test_starts_helpers_without_manager() {
  t=$(new_tmp helpers)
  live_env "$t"
  syspath=$(fake_path_no_managers "$t")
  stub_recorder "$t/stub" "cros-helpers-run"
  PATH="$t/stub:$syspath"; export PATH
  CROS_HELPERS="auto"; export CROS_HELPERS
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_starts_helpers_without_manager" "session exited nonzero"
    PATH="$SYS_PATH"; export PATH
    rm -rf "$t"; return
  fi
  if wait_for "$t/stub/cros-helpers-run.env"; then
    ok "test_starts_helpers_without_manager"
  else
    not_ok "test_starts_helpers_without_manager" "cros-helpers-run never started"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_flatpak_exports_in_xdg_data_dirs() {
  t=$(new_tmp flatpak)
  live_env "$t"
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  line=$(printf '%s\n' "$out" | sed -n 's/^xdg_data_dirs=//p')
  for want in "/var/lib/flatpak/exports/share" "$t/home/.local/share/flatpak/exports/share"; do
    count=$(printf '%s' ":$line:" | tr ':' '\n' | grep -c -x -F "$want" || true)
    if [ "$count" != "1" ]; then
      not_ok "test_flatpak_exports_in_xdg_data_dirs" "$want x$count in: $line"
      rm -rf "$t"; return
    fi
  done
  # Pre-existing entries are not duplicated.
  XDG_DATA_DIRS="/var/lib/flatpak/exports/share:/usr/share"; export XDG_DATA_DIRS
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  line=$(printf '%s\n' "$out" | sed -n 's/^xdg_data_dirs=//p')
  count=$(printf '%s' ":$line:" | tr ':' '\n' | grep -c -x -F "/var/lib/flatpak/exports/share" || true)
  if [ "$count" != "1" ]; then
    not_ok "test_flatpak_exports_in_xdg_data_dirs" "duplicated: $line"
  else
    ok "test_flatpak_exports_in_xdg_data_dirs"
  fi
  rm -rf "$t"
}

test_theme_scoped_to_session() {
  t=$(new_tmp theme)
  live_env "$t"
  CROS_THEME="1"; export CROS_THEME
  CROS_THEME_MODE="dark"; export CROS_THEME_MODE
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  gtk=$(sed -n 's/^GTK_THEME=//p' "$t/stub/chrome.env" 2>/dev/null)
  qt=$(sed -n 's/^QT_QPA_PLATFORMTHEME=//p' "$t/stub/chrome.env" 2>/dev/null)
  cfg=$(sed -n 's/^XDG_CONFIG_DIRS=//p' "$t/stub/chrome.env" 2>/dev/null)
  if [ "$gtk" != "CrosJelly-Dark" ]; then
    not_ok "test_theme_scoped_to_session" "GTK_THEME=$gtk"
  elif [ -z "$qt" ] || [ "$qt" = "(unset)" ]; then
    not_ok "test_theme_scoped_to_session" "QT_QPA_PLATFORMTHEME unset"
  else
    first_dir=$(printf '%s' "$cfg" | cut -d: -f1)
    if [ -f "$first_dir/gtk-3.0/settings.ini" ] && [ -f "$first_dir/gtk-4.0/settings.ini" ]; then
      if ! grep -q "CrosIcons-Dark" "$first_dir/gtk-3.0/settings.ini"; then
        not_ok "test_theme_scoped_to_session" "icon theme not dark in $first_dir"
      elif [ -e "$t/home/.config/gtk-3.0/settings.ini" ] \
          || [ -e "$t/home/.config/gtk-4.0/settings.ini" ]; then
        # ~/.config itself may now exist (user-dirs.dirs); the theme must
        # still not write its settings into the real home config.
        not_ok "test_theme_scoped_to_session" "theme touched ~/.config"
      else
        ok "test_theme_scoped_to_session"
      fi
    else
      not_ok "test_theme_scoped_to_session" "no settings.ini in $first_dir"
    fi
  fi
  rm -rf "$t"
}

test_polkit_and_portal_started() {
  t=$(new_tmp polkit)
  live_env "$t"
  stub_recorder "$t/stub" "polkit-kde-agent"
  stub_recorder "$t/stub" "xdg-desktop-portal"
  CROS_ASH_POLKIT_AGENT="0"; export CROS_ASH_POLKIT_AGENT
  CROS_PORTAL="auto"; export CROS_PORTAL
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_polkit_and_portal_started" "session exited nonzero"
    rm -rf "$t"; return
  fi
  if ! wait_for "$t/stub/polkit-kde-agent.env"; then
    not_ok "test_polkit_and_portal_started" "polkit agent never started"
  elif ! wait_for "$t/stub/xdg-desktop-portal.env"; then
    not_ok "test_polkit_and_portal_started" "portal never started"
  else
    desk=$(sed -n 's/^XDG_CURRENT_DESKTOP=//p' "$t/stub/xdg-desktop-portal.env")
    if [ "$desk" = "Cros" ]; then
      ok "test_polkit_and_portal_started"
    else
      not_ok "test_polkit_and_portal_started" "portal desktop=$desk"
    fi
  fi
  rm -rf "$t"
}

test_ash_polkit_agent_default() {
  t=$(new_tmp ashpolkit)
  live_env "$t"
  stub_recorder "$t/stub" "polkit-kde-agent"
  stub_recorder "$t/stub" "xdg-desktop-portal"
  CROS_PORTAL="auto"; export CROS_PORTAL
  # Default: Ash carries the built-in agent, no external one starts.
  unset CROS_ASH_POLKIT_AGENT
  sh "$SESSION_BIN" >/dev/null 2>&1
  sleep 1
  if [ -e "$t/stub/polkit-kde-agent.env" ]; then
    not_ok "test_ash_polkit_agent_default" "external agent started despite Ash built-in"
  elif ! wait_for "$t/stub/xdg-desktop-portal.env"; then
    not_ok "test_ash_polkit_agent_default" "portal never started"
  else
    ok "test_ash_polkit_agent_default"
  fi
  rm -rf "$t"
}

test_oobe_skipped_on_installed_system() {
  t=$(new_tmp oobe)
  live_env "$t"
  account="$(id -un)@local.cros"
  want_hash=$(printf '%s' "$account" | sha256sum | cut -d' ' -f1)

  # Case A: installed system (no CROS_FIRST_BOOT) marks OOBE done and
  # starts the logged-in Linux user's local session directly.
  mkdir -p "$t/data"
  printf '{"KeepMe":{"x":1},"LoggedInUsers":["other@example"]}' \
    >"$t/data/Local State"
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_oobe_skipped_on_installed_system" "session exited nonzero (installed)"
    rm -rf "$t"; return
  fi
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--login-user=$account"*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "missing --login-user=$account: $args"; rm -rf "$t"; return ;;
  esac
  case "$args" in
    *"--login-profile=$want_hash"*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "missing --login-profile=$want_hash: $args"; rm -rf "$t"; return ;;
  esac
  case "$args" in
    *"--login-manager"*) not_ok "test_oobe_skipped_on_installed_system" "login screen on installed system: $args"; rm -rf "$t"; return ;;
  esac
  if [ ! -e "$t/data/.oobe_completed" ]; then
    not_ok "test_oobe_skipped_on_installed_system" "no .oobe_completed marker"
    rm -rf "$t"; return
  fi
  state=$(cat "$t/data/Local State" 2>/dev/null)
  case "$state" in
    *'"OobeComplete": true'* | *'"OobeComplete":true'*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "OobeComplete not seeded: $state"; rm -rf "$t"; return ;;
  esac
  case "$state" in
    *"$account"*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "account not registered: $state"; rm -rf "$t"; return ;;
  esac
  case "$state" in
    *'"KeepMe"'*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "existing Local State clobbered: $state"; rm -rf "$t"; return ;;
  esac
  case "$state" in
    *'other@example'*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "existing user dropped: $state"; rm -rf "$t"; return ;;
  esac

  # Case B: CROS_FIRST_BOOT=1 shows the full OOBE: login manager, no
  # direct-login flags, no seeded completion state.
  rm -f "$t/stub/chrome.env"
  CROS_USER_DATA_DIR="$t/data-firstboot"; export CROS_USER_DATA_DIR
  CROS_FIRST_BOOT=1; export CROS_FIRST_BOOT
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_oobe_skipped_on_installed_system" "session exited nonzero (first boot)"
    rm -rf "$t"; return
  fi
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--login-manager"*) : ;;
    *) not_ok "test_oobe_skipped_on_installed_system" "first boot lacks --login-manager: $args"; rm -rf "$t"; return ;;
  esac
  case "$args" in
    *"--login-user="*) not_ok "test_oobe_skipped_on_installed_system" "first boot passes --login-user: $args"; rm -rf "$t"; return ;;
  esac
  if [ -e "$t/data-firstboot/.oobe_completed" ]; then
    not_ok "test_oobe_skipped_on_installed_system" "first boot seeded OOBE completion"
    rm -rf "$t"; return
  fi
  # A locale-only Local State is fine (initial app locale seed); OOBE
  # completion and account registration must stay absent.
  state=$(cat "$t/data-firstboot/Local State" 2>/dev/null)
  case "$state" in
    *'OobeComplete'*|*'LoggedInUsers'*)
      not_ok "test_oobe_skipped_on_installed_system" "first boot seeded OOBE state: $state"
      rm -rf "$t"; return ;;
  esac
  ok "test_oobe_skipped_on_installed_system"
  rm -rf "$t"
}

test_exo_socket_name() {
  t=$(new_tmp exo)
  live_env "$t"
  # exo appends --wayland-server-socket to $XDG_RUNTIME_DIR itself
  # (Server::Open), so the launcher must pass the bare socket name:
  # an absolute path doubles the runtime dir and the exo server fails.
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--wayland-server-socket=exo-wayland-0"*) : ;;
    *) not_ok "test_exo_socket_name" "socket not a bare name: $args"; rm -rf "$t"; return ;;
  esac
  case "$args" in
    *"--wayland-server-socket=/"*) not_ok "test_exo_socket_name" "absolute socket path: $args"; rm -rf "$t"; return ;;
  esac
  EXO_WAYLAND_DISPLAY="exo-test-1"; export EXO_WAYLAND_DISPLAY
  rm -f "$t/stub/chrome.env"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  args=$(sed -n '1p' "$t/stub/chrome.env" 2>/dev/null)
  case "$args" in
    *"--wayland-server-socket=exo-test-1"*) ok "test_exo_socket_name" ;;
    *) not_ok "test_exo_socket_name" "custom socket not honored: $args" ;;
  esac
  rm -rf "$t"
}

test_policy_seed_declares_unmanaged() {
  t=$(new_tmp policyseed)
  live_env "$t"
  account="$(id -un)@local.cros"
  # The direct-login path creates the profile synchronously
  # (force_immediate_policy_load), so a user whose ProfileRequiresPolicy is
  # still unknown trips the Exiting-non-stub-session guard and is signed out.
  # Local users are unmanaged: the seed must record that in KnownUsers.
  mkdir -p "$t/data"
  sh "$SESSION_BIN" >/dev/null 2>&1
  state=$(cat "$t/data/Local State" 2>/dev/null)
  case "$state" in
    *'"profile_requires_policy": false'* | *'"profile_requires_policy":false'*) : ;;
    *) not_ok "test_policy_seed_declares_unmanaged" "policy-free not seeded: $state"; rm -rf "$t"; return ;;
  esac
  case "$state" in
    *'"email": "'$account'"'* | *'"email":"'$account'"'*) : ;;
    *) not_ok "test_policy_seed_declares_unmanaged" "KnownUsers entry not seeded for $account"; rm -rf "$t"; return ;;
  esac
  # A KnownUsers entry without the key gains it (additive only).
  mkdir -p "$t/data-nokey"
  printf '{"KnownUsers":[{"email":"%s"}]}' "$account" >"$t/data-nokey/Local State"
  CROS_USER_DATA_DIR="$t/data-nokey"; export CROS_USER_DATA_DIR
  sh "$SESSION_BIN" >/dev/null 2>&1
  state=$(cat "$t/data-nokey/Local State" 2>/dev/null)
  case "$state" in
    *'"profile_requires_policy": false'* | *'"profile_requires_policy":false'*) : ;;
    *) not_ok "test_policy_seed_declares_unmanaged" "key not added to existing entry: $state"; rm -rf "$t"; return ;;
  esac
  emails=$(printf '%s' "$state" | grep -o '"email"' | wc -l)
  if [ "$emails" != "1" ]; then
    not_ok "test_policy_seed_declares_unmanaged" "KnownUsers entry duplicated: $state"
    rm -rf "$t"; return
  fi
  # A pre-existing marking is never overridden.
  mkdir -p "$t/data-managed"
  printf '{"KnownUsers":[{"email":"%s","profile_requires_policy":true}]}' "$account" \
    >"$t/data-managed/Local State"
  CROS_USER_DATA_DIR="$t/data-managed"; export CROS_USER_DATA_DIR
  sh "$SESSION_BIN" >/dev/null 2>&1
  state=$(cat "$t/data-managed/Local State" 2>/dev/null)
  case "$state" in
    *'"profile_requires_policy": true'* | *'"profile_requires_policy":true'*) ok "test_policy_seed_declares_unmanaged" ;;
    *) not_ok "test_policy_seed_declares_unmanaged" "managed marking overridden: $state" ;;
  esac
  rm -rf "$t"
}

test_portal_bin_override() {
  t=$(new_tmp portalbin)
  live_env "$t"
  syspath=$(fake_path_no_managers "$t" "xdg-desktop-portal")
  stub_recorder "$t/stub" "my-portal"
  PATH="$t/stub:$syspath"; export PATH
  CROS_PORTAL="auto"; export CROS_PORTAL
  CROS_PORTAL_BIN="$t/stub/my-portal"; export CROS_PORTAL_BIN
  # No xdg-desktop-portal on PATH (some distros only ship the libexec
  # binary): the explicit override must still start the portal.
  if ! sh "$SESSION_BIN" >/dev/null 2>&1; then
    not_ok "test_portal_bin_override" "session exited nonzero"
    PATH="$SYS_PATH"; export PATH
    rm -rf "$t"; return
  fi
  if wait_for "$t/stub/my-portal.env"; then
    ok "test_portal_bin_override"
  else
    not_ok "test_portal_bin_override" "CROS_PORTAL_BIN never started"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_portal_conf_routes_to_backend() {
  # The session overlay carries the live portals.conf (XDG_CONFIG_DIRS).
  # Its routing must match what the cros backend implements (Settings,
  # Screenshot, ScreenCast, Inhibit, Wallpaper, GlobalShortcuts in
  # cros-helpers' portal): FileChooser/AppChooser fall through to gtk.
  conf="$REPO_ROOT/data/xdg/xdg-desktop-portal/cros-portals.conf"
  for want in "default=cros;gtk" \
      "org.freedesktop.impl.portal.FileChooser=gtk" \
      "org.freedesktop.impl.portal.AppChooser=gtk"; do
    if ! grep -q -F "$want" "$conf" 2>/dev/null; then
      not_ok "test_portal_conf_routes_to_backend" "missing $want"
      return
    fi
  done
  if grep -q -F "FileChooser=cros" "$conf" 2>/dev/null; then
    not_ok "test_portal_conf_routes_to_backend" "FileChooser routed to unimplemented cros backend"
    return
  fi
  ok "test_portal_conf_routes_to_backend"
}

# nested_stub_session <dir>: fake cros-session for cros-nested: records the
# bus address, pings the private system bus, exits 3 (status passthrough).
nested_stub_session() {
  cat >"$1/nested-session-stub" <<'EOF'
#!/bin/sh
out="${CROS_STUB_OUT:?}"
{
  printf 'DBUS_SYSTEM_BUS_ADDRESS=%s\n' "${DBUS_SYSTEM_BUS_ADDRESS-(unset)}"
  printf 'XDG_RUNTIME_DIR=%s\n' "${XDG_RUNTIME_DIR-(unset)}"
  printf 'WAYLAND_DISPLAY=%s\n' "${WAYLAND_DISPLAY-(unset)}"
  printf 'PIPEWIRE_REMOTE=%s\n' "${PIPEWIRE_REMOTE-(unset)}"
  printf 'PULSE_SERVER=%s\n' "${PULSE_SERVER-(unset)}"
  case "${WAYLAND_DISPLAY:-}" in
    ""|/*) printf 'wayland_link=none\n' ;;
    *) printf 'wayland_link=%s\n' \
        "$(readlink "${XDG_RUNTIME_DIR}/${WAYLAND_DISPLAY}" 2>/dev/null || echo none)" ;;
  esac
  if [ -n "${DBUS_SYSTEM_BUS_ADDRESS:-}" ] \
      && dbus-send --system --print-reply --dest=org.freedesktop.DBus \
        /org/freedesktop/DBus org.freedesktop.DBus.Peer.Ping \
        >/dev/null 2>&1; then
    printf 'bus_ping=ok\n'
  else
    printf 'bus_ping=fail\n'
  fi
} >"$out/nested-session-stub.env"
exit 3
EOF
  chmod +x "$1/nested-session-stub"
}

test_nested_dry_run() {
  t=$(new_tmp nesteddry)
  live_env "$t"
  nested_stub_session "$t/stub"
  CROS_NESTED_DRY_RUN=1; export CROS_NESTED_DRY_RUN
  CROS_NESTED_PRIVATE_RUNTIME=0; export CROS_NESTED_PRIVATE_RUNTIME
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  out=$(sh "$REPO_ROOT/bin/cros-nested" --some-flag 2>/dev/null)
  case "$out" in
    *"bus_socket=$t/run/cros-system-bus"*) : ;;
    *) not_ok "test_nested_dry_run" "bus socket not planned: $out"; rm -rf "$t"; return ;;
  esac
  case "$out" in
    *"bus_address=unix:path=$t/run/cros-system-bus"*) : ;;
    *) not_ok "test_nested_dry_run" "bus address not planned: $out"; rm -rf "$t"; return ;;
  esac
  case "$out" in
    *"launch_command=$t/stub/nested-session-stub <--some-flag>"*) : ;;
    *) not_ok "test_nested_dry_run" "launch not planned: $out"; rm -rf "$t"; return ;;
  esac
  if [ -e "$t/run/cros-system-bus" ]; then
    not_ok "test_nested_dry_run" "dry run created the bus socket"
  else
    ok "test_nested_dry_run"
  fi
  rm -rf "$t"
}

test_nested_starts_bus_and_supervises() {
  t=$(new_tmp nestlive)
  if ! command -v dbus-daemon >/dev/null 2>&1 \
      || ! command -v dbus-send >/dev/null 2>&1; then
    N=$((N + 1)); PASS=$((PASS + 1))
    printf 'ok %d - %s # SKIP no dbus-daemon/dbus-send\n' "$N" "test_nested_starts_bus_and_supervises"
    rm -rf "$t"; return
  fi
  live_env "$t"
  nested_stub_session "$t/stub"
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  CROS_NESTED_PRIVATE_RUNTIME=0; export CROS_NESTED_PRIVATE_RUNTIME
  # Containers have no system bus at all, and chrome aborts on a NULL
  # system connection: nested must provide a live one and clean it up.
  sh "$REPO_ROOT/bin/cros-nested" >/dev/null 2>&1
  status=$?
  if [ "$status" != "3" ]; then
    not_ok "test_nested_starts_bus_and_supervises" "status $status, want stub status 3"
    rm -rf "$t"; return
  fi
  if ! wait_for "$t/stub/nested-session-stub.env"; then
    not_ok "test_nested_starts_bus_and_supervises" "session stub never ran"
    rm -rf "$t"; return
  fi
  addr=$(sed -n 's/^DBUS_SYSTEM_BUS_ADDRESS=//p' "$t/stub/nested-session-stub.env")
  ping=$(sed -n 's/^bus_ping=//p' "$t/stub/nested-session-stub.env")
  if [ "$addr" != "unix:path=$t/run/cros-system-bus" ]; then
    not_ok "test_nested_starts_bus_and_supervises" "bus address $addr"
  elif [ "$ping" != "ok" ]; then
    not_ok "test_nested_starts_bus_and_supervises" "private bus did not answer"
  elif [ -e "$t/run/cros-system-bus" ]; then
    not_ok "test_nested_starts_bus_and_supervises" "bus socket leaked"
  else
    ok "test_nested_starts_bus_and_supervises"
  fi
  rm -rf "$t"
}

test_nested_defaults_to_wayland() {
  t=$(new_tmp nestozone)
  live_env "$t"
  nested_stub_session "$t/stub"
  CROS_NESTED_DRY_RUN=1; export CROS_NESTED_DRY_RUN
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  WAYLAND_DISPLAY="wayland-9"; export WAYLAND_DISPLAY
  unset CROS_OZONE_PLATFORM
  out=$(sh "$REPO_ROOT/bin/cros-nested" 2>/dev/null)
  case "$out" in
    *"ozone_platform=wayland"*) : ;;
    *) not_ok "test_nested_defaults_to_wayland" "nested did not default to wayland: $out"; rm -rf "$t"; return ;;
  esac
  CROS_OZONE_PLATFORM="drm"; export CROS_OZONE_PLATFORM
  out=$(sh "$REPO_ROOT/bin/cros-nested" 2>/dev/null)
  case "$out" in
    *"ozone_platform=drm"*) ok "test_nested_defaults_to_wayland" ;;
    *) not_ok "test_nested_defaults_to_wayland" "explicit ozone overridden: $out" ;;
  esac
  rm -rf "$t"
}

test_software_fallback
test_oobe_skipped_on_installed_system
test_shell_only_flag
test_launcher_flags
test_nested_wayland
test_features_conf
test_xwayland_started
test_xwayland_absent_boots
test_no_weston
test_no_systemd_calls
test_starts_helpers_without_manager
test_flatpak_exports_in_xdg_data_dirs
test_theme_scoped_to_session
test_polkit_and_portal_started
test_ash_polkit_agent_default
test_exo_socket_name
test_policy_seed_declares_unmanaged
test_portal_bin_override
test_portal_conf_routes_to_backend
test_nested_dry_run
test_nested_starts_bus_and_supervises
test_nested_defaults_to_wayland

# shell_lang_env: live_env plus a clean locale slate for cros-shell runs.
shell_lang_env() {
  live_env "$1"
  unset CROS_LANG LC_ALL LC_MESSAGES LANG LANGUAGE
  CROS_SHELL_DRY_RUN=1; export CROS_SHELL_DRY_RUN
}

# dry_lang: run cros-shell dry, print the chrome_command line.
dry_lang() {
  LANG="${LANG:-}" LC_ALL="${LC_ALL:-}" LC_MESSAGES="${LC_MESSAGES:-}" \
    sh "$SHELL_BIN" 2>/dev/null | sed -n 's/^chrome_command=//p'
}

test_shell_lang_from_env_first_run() {
  t=$(new_tmp langfirst); shell_lang_env "$t"
  LANG="pt_BR.UTF-8"; export LANG
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--lang=pt-BR>"*) : ;;
    *) not_ok "test_shell_lang_from_env_first_run" "no --lang=pt-BR: $cmd"; rm -rf "$t"; return ;;
  esac
  pref=$(python3 -c 'import json;print(json.load(open("'"$t"'/data/Local State"))["intl"]["app_locale"])' 2>/dev/null)
  marker=$(cat "$t/userconf/seeded_locale" 2>/dev/null)
  if [ "$pref" = "pt-BR" ] && [ "$marker" = "pt-BR" ]; then
    ok "test_shell_lang_from_env_first_run"
  else
    not_ok "test_shell_lang_from_env_first_run" "pref=$pref marker=$marker"
  fi
  rm -rf "$t"
}

test_shell_lang_message_precedence() {
  t=$(new_tmp langprec); shell_lang_env "$t"
  LANG="en_US.UTF-8"; LC_MESSAGES="pt_BR.UTF-8"; export LANG LC_MESSAGES
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--lang=pt-BR>"*) : ;;
    *) not_ok "test_shell_lang_message_precedence" "LC_MESSAGES lost: $cmd"; rm -rf "$t"; return ;;
  esac
  LC_ALL="C"; export LC_ALL
  cmd=$(dry_lang)
  case "$cmd" in
    *"--lang="*) not_ok "test_shell_lang_message_precedence" "LC_ALL=C still passes --lang: $cmd" ;;
    *) ok "test_shell_lang_message_precedence" ;;
  esac
  rm -rf "$t"
}

test_shell_lang_skips_c_and_empty() {
  t=$(new_tmp langc); shell_lang_env "$t"
  LANG="C"; export LANG
  cmd=$(dry_lang)
  case "$cmd" in
    *"--lang="*) not_ok "test_shell_lang_skips_c_and_empty" "LANG=C passes --lang: $cmd"; rm -rf "$t"; return ;;
  esac
  [ -e "$t/data/Local State" ] && { not_ok "test_shell_lang_skips_c_and_empty" "LANG=C seeded Local State"; rm -rf "$t"; return; }
  unset LANG
  cmd=$(sh "$SHELL_BIN" 2>/dev/null | sed -n 's/^chrome_command=//p')
  case "$cmd" in
    *"--lang="*) not_ok "test_shell_lang_skips_c_and_empty" "unset LANG passes --lang: $cmd" ;;
    *) ok "test_shell_lang_skips_c_and_empty" ;;
  esac
  rm -rf "$t"
}

test_shell_lang_keeps_in_ui_choice() {
  t=$(new_tmp langui); shell_lang_env "$t"
  mkdir -p "$t/data"
  printf '{"intl":{"app_locale":"pt-BR"}}' >"$t/data/Local State"
  printf 'en-US' >"$t/userconf/seeded_locale"
  LANG="en_US.UTF-8"; export LANG
  cmd=$(dry_lang)
  case "$cmd" in
    *"--lang="*) not_ok "test_shell_lang_keeps_in_ui_choice" "in-UI choice overridden: $cmd"; rm -rf "$t"; return ;;
  esac
  pref=$(python3 -c 'import json;print(json.load(open("'"$t"'/data/Local State"))["intl"]["app_locale"])')
  if [ "$pref" = "pt-BR" ]; then
    ok "test_shell_lang_keeps_in_ui_choice"
  else
    not_ok "test_shell_lang_keeps_in_ui_choice" "pref clobbered: $pref"
  fi
  rm -rf "$t"
}

test_shell_lang_reseeds_on_system_change() {
  t=$(new_tmp langreseed); shell_lang_env "$t"
  mkdir -p "$t/data"
  printf '{"intl":{"app_locale":"en-US"}}' >"$t/data/Local State"
  printf 'en-US' >"$t/userconf/seeded_locale"
  LANG="pt_BR.UTF-8"; export LANG
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--lang=pt-BR>"*) : ;;
    *) not_ok "test_shell_lang_reseeds_on_system_change" "system change ignored: $cmd"; rm -rf "$t"; return ;;
  esac
  pref=$(python3 -c 'import json;print(json.load(open("'"$t"'/data/Local State"))["intl"]["app_locale"])')
  marker=$(cat "$t/userconf/seeded_locale")
  if [ "$pref" = "pt-BR" ] && [ "$marker" = "pt-BR" ]; then
    ok "test_shell_lang_reseeds_on_system_change"
  else
    not_ok "test_shell_lang_reseeds_on_system_change" "pref=$pref marker=$marker"
  fi
  rm -rf "$t"
}

test_shell_lang_explicit_wins() {
  t=$(new_tmp langexplicit); shell_lang_env "$t"
  LANG="pt_BR.UTF-8"; CROS_LANG="fr-FR"; export LANG CROS_LANG
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--lang=fr-FR>"*) ok "test_shell_lang_explicit_wins" ;;
    *) not_ok "test_shell_lang_explicit_wins" "CROS_LANG lost: $cmd" ;;
  esac
  rm -rf "$t"
}

test_shell_lang_from_env_first_run
test_shell_lang_message_precedence
test_shell_lang_skips_c_and_empty
test_shell_lang_keeps_in_ui_choice
test_shell_lang_reseeds_on_system_change
test_shell_lang_explicit_wins

# stub_chrome_twice <dir>: first launch exits 0 (a restart), the second
# records the relaunch and stops the session supervisor.
stub_chrome_twice() {
  cat >"$1/chrome" <<'EOF'
#!/bin/sh
out="${CROS_STUB_OUT:?}"
count_file="$out/chrome.count"
n=0
[ -f "$count_file" ] && n=$(cat "$count_file")
n=$((n + 1))
printf '%s' "$n" >"$count_file"
if [ "$n" -ge 2 ]; then
  printf 'relaunched\n' >"$out/chrome.relaunched"
  kill -TERM "$PPID" 2>/dev/null
fi
exit 0
EOF
  chmod +x "$1/chrome"
}

test_session_relaunches_after_exit() {
  t=$(new_tmp relaunch)
  live_env "$t"
  stub_chrome_twice "$t/stub"
  # Default supervision: relaunch whatever exit chrome reports.
  unset CROS_SESSION_ON_EXIT
  CROS_RESTART_DELAY=0; export CROS_RESTART_DELAY
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -f "$t/stub/chrome.relaunched" ]; then
    ok "test_session_relaunches_after_exit"
  else
    not_ok "test_session_relaunches_after_exit" \
      "chrome ran $(cat "$t/stub/chrome.count" 2>/dev/null || echo 0)x, want 2"
  fi
  rm -rf "$t"
}

test_session_relaunches_after_exit

# xkb_env: live_env with deterministic keymap inputs (no localectl, fake
# vconsole/rc.conf/symbols, clean XKB slate).
xkb_env() {
  live_env "$1"
  syspath=$(fake_path_no_managers "$1" localectl)
  PATH="$1/stub:$syspath"; export PATH
  unset CROS_XKB_LAYOUT CROS_XKB_VARIANT XKB_DEFAULT_LAYOUT XKB_DEFAULT_VARIANT
  unset LC_ALL LC_MESSAGES LANG
  mkdir -p "$1/symbols"
  for layout in us br es de fr it gb ru pt cz pl be ca ch no se fi dk; do
    : >>"$1/symbols/$layout"
  done
  CROS_VCONSOLE_CONF="$1/vconsole.conf"; export CROS_VCONSOLE_CONF
  CROS_RCCONF="$1/rc.conf"; export CROS_RCCONF
  CROS_XKB_SYMBOLS_DIR="$1/symbols"; export CROS_XKB_SYMBOLS_DIR
}

test_xkb_from_vconsole() {
  t=$(new_tmp xkbvc); xkb_env "$t"
  printf 'KEYMAP="br-abnt2"\n' >"$t/vconsole.conf"
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"xkb_layout=br"*) : ;;
    *) not_ok "test_xkb_from_vconsole" "plan lacks xkb_layout=br: $out"; PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return ;;
  esac
  case "$out" in
    *"xkb_ime=xkb:br::por"*) : ;;
    *) not_ok "test_xkb_from_vconsole" "plan lacks br IME: $out"; PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return ;;
  esac
  CROS_SESSION_DRY_RUN=0; export CROS_SESSION_DRY_RUN
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  layout=$(sed -n 's/^XKB_DEFAULT_LAYOUT=//p' "$t/stub/chrome.env" 2>/dev/null)
  [ "$layout" = "br" ] || { not_ok "test_xkb_from_vconsole" "chrome env layout=$layout"; PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return; }
  account="$(id -un)@local.cros"
  hash=$(printf '%s' "$account" | sha256sum | cut -d' ' -f1)
  current=$(python3 -c 'import json;print(json.load(open("'"$t"'/data/u-'"$hash"'/Preferences"))["settings"]["language"]["current_input_method"])' 2>/dev/null)
  [ "$current" = "xkb:br::por" ] || { not_ok "test_xkb_from_vconsole" "IME seed=$current"; PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return; }
  ok "test_xkb_from_vconsole"
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_xkb_explicit_wins() {
  t=$(new_tmp xkbexp); xkb_env "$t"
  printf 'KEYMAP="br-abnt2"\n' >"$t/vconsole.conf"
  CROS_XKB_LAYOUT="de"; export CROS_XKB_LAYOUT
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"xkb_layout=de"*|*"xkb_ime=xkb:de::ger"*) ok "test_xkb_explicit_wins" ;;
    *) not_ok "test_xkb_explicit_wins" "CROS_XKB_LAYOUT lost: $out" ;;
  esac
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_xkb_lang_fallback() {
  t=$(new_tmp xkblang); xkb_env "$t"
  LANG="es_ES.UTF-8"; export LANG
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"xkb_layout=es"*|*"xkb_ime=xkb:es::spa"*) ok "test_xkb_lang_fallback" ;;
    *) not_ok "test_xkb_lang_fallback" "LANG fallback lost: $out" ;;
  esac
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_xkb_keeps_user_ime() {
  t=$(new_tmp xkbuser); xkb_env "$t"
  printf 'KEYMAP="br-abnt2"\n' >"$t/vconsole.conf"
  account="$(id -un)@local.cros"
  hash=$(printf '%s' "$account" | sha256sum | cut -d' ' -f1)
  mkdir -p "$t/data/u-$hash"
  printf '{"settings":{"language":{"current_input_method":"xkb:us::eng"}}}' \
    >"$t/data/u-$hash/Preferences"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  current=$(python3 -c 'import json;print(json.load(open("'"$t"'/data/u-'"$hash"'/Preferences"))["settings"]["language"]["current_input_method"])')
  if [ "$current" = "xkb:us::eng" ]; then
    ok "test_xkb_keeps_user_ime"
  else
    not_ok "test_xkb_keeps_user_ime" "user IME clobbered: $current"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_xkb_unknown_layout_skips_seed() {
  t=$(new_tmp xkbunknown); xkb_env "$t"
  printf 'KEYMAP="xx-bogus"\n' >"$t/vconsole.conf"
  LANG="C"; export LANG
  CROS_SESSION_DRY_RUN=1; export CROS_SESSION_DRY_RUN
  out=$(sh "$SESSION_BIN" 2>/dev/null)
  case "$out" in
    *"xkb_ime="*) not_ok "test_xkb_unknown_layout_skips_seed" "bogus layout seeded IME: $out" ;;
    *) ok "test_xkb_unknown_layout_skips_seed" ;;
  esac
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_xkb_from_vconsole
test_xkb_explicit_wins
test_xkb_lang_fallback
test_xkb_keeps_user_ime
test_xkb_unknown_layout_skips_seed

# stub_xdg_open <dir>: recorder for xdg-open, exit 0.
stub_xdg_open() {
  cat >"$1/xdg-open" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${CROS_STUB_OUT:?}/xdg-open.called"
exit 0
EOF
  chmod +x "$1/xdg-open"
}

# stub_dbus_send <dir>: recorder for dbus-send, exit 0.
stub_dbus_send() {
  cat >"$1/dbus-send" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${CROS_STUB_OUT:?}/dbus-send.called"
exit 0
EOF
  chmod +x "$1/dbus-send"
}

test_open_url_http_uses_xdg_open() {
  t=$(new_tmp openurl); live_env "$t"
  stub_xdg_open "$t/stub"
  stub_fail "$t/stub" "dbus-send"
  CROS_STUB_OUT="$t/stub"; export CROS_STUB_OUT
  HOME="$t/home" XDG_RUNTIME_DIR="$t/run"; export HOME XDG_RUNTIME_DIR
  PATH="$t/stub:/run/current-system/sw/bin:/usr/bin:/bin"; export PATH
  if ! sh "$REPO_ROOT/bin/cros-open-url" "https://example.com/x" >/dev/null 2>&1; then
    not_ok "test_open_url_http_uses_xdg_open" "http URL exited nonzero"
    PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return
  fi
  called=$(cat "$t/stub/xdg-open.called" 2>/dev/null)
  if [ "$called" = "https://example.com/x" ] \
      && [ ! -e "$t/stub/dbus-send.called" ]; then
    ok "test_open_url_http_uses_xdg_open"
  else
    not_ok "test_open_url_http_uses_xdg_open" "xdg-open got: $called"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_open_url_file_uses_browser_service() {
  t=$(new_tmp openfile); live_env "$t"
  stub_dbus_send "$t/stub"
  stub_fail "$t/stub" "xdg-open"
  CROS_STUB_OUT="$t/stub"; export CROS_STUB_OUT
  HOME="$t/home" XDG_RUNTIME_DIR="$t/run"; export HOME XDG_RUNTIME_DIR
  PATH="$t/stub:/run/current-system/sw/bin:/usr/bin:/bin"; export PATH
  touch "$t/home/page.html"
  if ! sh "$REPO_ROOT/bin/cros-open-url" "$t/home/page.html" >/dev/null 2>&1; then
    not_ok "test_open_url_file_uses_browser_service" "file exited nonzero"
    PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return
  fi
  if grep -q "org.cros.Browser.OpenURL" "$t/stub/dbus-send.called" 2>/dev/null \
      && grep -q "file://" "$t/stub/dbus-send.called" 2>/dev/null \
      && [ ! -e "$t/stub/xdg-open.called" ]; then
    ok "test_open_url_file_uses_browser_service"
  else
    not_ok "test_open_url_file_uses_browser_service" \
      "$(cat "$t/stub/dbus-send.called" 2>/dev/null)"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_open_url_missing_xdg_open_fails_loud() {
  t=$(new_tmp opennoxdg); live_env "$t"
  syspath=$(fake_path_no_managers "$t" xdg-open)
  stub_dbus_send "$t/stub"
  CROS_STUB_OUT="$t/stub"; export CROS_STUB_OUT
  HOME="$t/home" XDG_RUNTIME_DIR="$t/run"; export HOME XDG_RUNTIME_DIR
  PATH="$t/stub:$syspath"; export PATH
  err=$(sh "$REPO_ROOT/bin/cros-open-url" "https://example.com/" 2>&1)
  status=$?
  if [ "$status" -ne 0 ] && [ ! -e "$t/stub/dbus-send.called" ]; then
    case "$err" in
      *"xdg-open"*) ok "test_open_url_missing_xdg_open_fails_loud" ;;
      *) not_ok "test_open_url_missing_xdg_open_fails_loud" "stderr hid the cause: $err" ;;
    esac
  else
    not_ok "test_open_url_missing_xdg_open_fails_loud" "status=$status, silently misrouted"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_open_url_http_uses_xdg_open
test_open_url_file_uses_browser_service
test_open_url_missing_xdg_open_fails_loud

test_audio_ensured() {
  t=$(new_tmp audio); live_env "$t"
  stub_recorder "$t/stub" "cros-audio"
  unset CROS_AUDIO
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -e "$t/stub/cros-audio.env" ] \
      && grep -q "ensure" "$t/stub/cros-audio.env" 2>/dev/null; then
    : # ensured by default; now the opt-out.
  else
    not_ok "test_audio_ensured" "cros-audio ensure never ran"
    rm -rf "$t"; return
  fi
  rm -f "$t/stub/cros-audio.env" "$t/stub/chrome.env"
  CROS_AUDIO=0; export CROS_AUDIO
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -e "$t/stub/cros-audio.env" ]; then
    not_ok "test_audio_ensured" "cros-audio ran with CROS_AUDIO=0"
  else
    ok "test_audio_ensured"
  fi
  rm -rf "$t"
}

test_audio_ensured

test_no_browser_scheme_handler() {
  # Cros ships no browser: no .desktop may claim http(s), or
  # cros-open-url -> xdg-open would loop back into Cros.
  if grep -r "x-scheme-handler/http" "$REPO_ROOT/data/applications/" \
      2>/dev/null; then
    not_ok "test_no_browser_scheme_handler" "a .desktop claims http(s)"
  else
    ok "test_no_browser_scheme_handler"
  fi
}

test_no_browser_scheme_handler

test_shell_xdg_user_dirs() {
  # user-dirs.dirs wins: localized names, an absolute path outside $HOME,
  # Screenshots only inside XDG_PICTURES_DIR, and the one-time cleanup of
  # the empty English folders older Cros created (referenced or non-empty
  # folders stay).
  t=$(new_tmp xdgdirs); live_env "$t"
  unset CROS_ENABLE_LOCAL_ACCOUNTS
  mkdir -p "$t/home/.config" "$t/home/Desktop" "$t/home/Downloads" \
      "$t/home/Music" "$t/home/Videos" "$t/home/Pictures/Screenshots"
  : >"$t/home/Music/keep.txt"
  cat >"$t/home/.config/user-dirs.dirs" <<EOF
XDG_DESKTOP_DIR="\$HOME/Desktop"
XDG_DOCUMENTS_DIR="\$HOME/Documentos"
XDG_DOWNLOAD_DIR="$t/media/Downloads"
XDG_MUSIC_DIR="\$HOME/Musica"
XDG_PICTURES_DIR="\$HOME/Imagens"
XDG_VIDEOS_DIR="\$HOME/Videos"
EOF
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  fail=""
  [ -d "$t/home/Imagens/Screenshots" ] || fail="no Imagens/Screenshots"
  [ -d "$t/home/Desktop" ] || fail="$fail referenced Desktop removed"
  [ -d "$t/home/Videos" ] || fail="$fail referenced Videos removed"
  [ ! -e "$t/home/Downloads" ] || fail="$fail unreferenced empty Downloads kept"
  [ -f "$t/home/Music/keep.txt" ] || fail="$fail non-empty Music removed"
  [ ! -e "$t/home/Pictures" ] || fail="$fail old Pictures/Screenshots kept"
  [ ! -e "$t/home/Documents" ] && [ ! -e "$t/home/Documentos" ] \
    || fail="$fail Documents/Documentos created"
  if [ -n "$fail" ]; then
    not_ok "test_shell_xdg_user_dirs" "$fail"
    rm -rf "$t"; return
  fi
  # Cleanup is one-time: a later empty unreferenced folder survives.
  mkdir -p "$t/home/Downloads"
  rm -f "$t/stub/chrome.env"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  if [ -d "$t/home/Downloads" ]; then
    ok "test_shell_xdg_user_dirs"
  else
    not_ok "test_shell_xdg_user_dirs" "cleanup ran twice"
  fi
  rm -rf "$t"
}

test_shell_xdg_user_dirs

test_shell_xdg_user_dirs_update() {
  # No user-dirs.dirs: the distro's xdg-user-dirs-update creates it
  # (localized by LANG); Screenshots then follows the new pictures dir.
  t=$(new_tmp xdgdirsupdate); live_env "$t"
  unset CROS_ENABLE_LOCAL_ACCOUNTS
  cat >"$t/stub/xdg-user-dirs-update" <<'EOF'
#!/bin/sh
printf 'called\n' >"${CROS_STUB_OUT:?}/update.called"
mkdir -p "${XDG_CONFIG_HOME:?}/" "$HOME/Imagens"
printf 'XDG_PICTURES_DIR="$HOME/Imagens"\n' >"$XDG_CONFIG_HOME/user-dirs.dirs"
EOF
  chmod +x "$t/stub/xdg-user-dirs-update"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  if [ -e "$t/stub/update.called" ] \
      && [ -d "$t/home/Imagens/Screenshots" ] \
      && [ ! -e "$t/home/Pictures" ] && [ ! -e "$t/home/Desktop" ]; then
    ok "test_shell_xdg_user_dirs_update"
  else
    not_ok "test_shell_xdg_user_dirs_update" \
      "called=$([ -e "$t/stub/update.called" ] && echo y || echo n) \
shots=$([ -d "$t/home/Imagens/Screenshots" ] && echo y || echo n)"
  fi
  rm -rf "$t"
}

test_shell_xdg_user_dirs_update

test_shell_xdg_user_dirs_absent() {
  # Neither user-dirs.dirs nor xdg-user-dirs-update: create nothing.
  t=$(new_tmp xdgdirsabsent); live_env "$t"
  unset CROS_ENABLE_LOCAL_ACCOUNTS
  mkdir -p "$t/home/Music"
  PATH=$(fake_path_no_managers "$t" xdg-user-dirs-update); export PATH
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  fail=""
  [ ! -e "$t/home/.config/user-dirs.dirs" ] || fail="user-dirs.dirs created"
  [ ! -e "$t/home/Pictures" ] || fail="$fail Pictures created"
  [ ! -e "$t/home/Desktop" ] || fail="$fail Desktop created"
  [ ! -e "$t/home/Music" ] || fail="$fail unreferenced empty Music kept"
  if [ -n "$fail" ]; then
    not_ok "test_shell_xdg_user_dirs_absent" "$fail"
  else
    ok "test_shell_xdg_user_dirs_absent"
  fi
  PATH="$SYS_PATH"; export PATH
  rm -rf "$t"
}

test_shell_xdg_user_dirs_absent

test_shell_xdg_user_dirs_dry_run() {
  # Dry runs are pure: no Screenshots creation, no cleanup.
  t=$(new_tmp xdgdirsdry); shell_lang_env "$t"
  mkdir -p "$t/home/.config" "$t/home/Music"
  printf 'XDG_PICTURES_DIR="$HOME/Imagens"\n' \
    >"$t/home/.config/user-dirs.dirs"
  sh "$SHELL_BIN" >/dev/null 2>&1
  if [ ! -e "$t/home/Imagens" ] && [ -d "$t/home/Music" ]; then
    ok "test_shell_xdg_user_dirs_dry_run"
  else
    not_ok "test_shell_xdg_user_dirs_dry_run" "dry run touched the home dir"
  fi
  rm -rf "$t"
}

test_shell_xdg_user_dirs_dry_run

test_shell_cros_components_pinned() {
  # The stock (pre-Jellybean) Files UI is pinned in every session.
  t=$(new_tmp croscomp); shell_lang_env "$t"
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--disable-features=CrosComponents>"*) : ;;
    *) not_ok "test_shell_cros_components_pinned" "no pin: $cmd"; rm -rf "$t"; return ;;
  esac
  CROS_DISABLE_FEATURES="FooBar"; export CROS_DISABLE_FEATURES
  cmd=$(dry_lang)
  case "$cmd" in
    *"<--disable-features=CrosComponents,FooBar>"*) : ;;
    *) not_ok "test_shell_cros_components_pinned" "pin+env lost: $cmd"; rm -rf "$t"; return ;;
  esac
  ok "test_shell_cros_components_pinned"
  rm -rf "$t"
}

test_shell_cros_components_pinned

# pipewire_stub <dir> <name>: fake audio daemon: records env, then sleeps
# so the supervisor's kill-by-PID is real (dies on TERM).
pipewire_stub() {
  cat >"$1/$2" <<'EOF'
#!/bin/sh
out="${CROS_STUB_OUT:?}"
name=$(basename -- "$0")
{
  printf 'pid=%s\n' "$$"
  printf 'XDG_RUNTIME_DIR=%s\n' "${XDG_RUNTIME_DIR-(unset)}"
  printf 'WAYLAND_DISPLAY=%s\n' "${WAYLAND_DISPLAY-(unset)}"
} >"$out/$name.pwenv"
exec sleep 30
EOF
  chmod +x "$1/$2"
}

test_nested_private_runtime_dry_run() {
  t=$(new_tmp nestprivdry)
  live_env "$t"
  nested_stub_session "$t/stub"
  pipewire_stub "$t/stub" "pipewire"
  pipewire_stub "$t/stub" "wireplumber"
  CROS_NESTED_DRY_RUN=1; export CROS_NESTED_DRY_RUN
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  WAYLAND_DISPLAY="wayland-9"; export WAYLAND_DISPLAY
  PATH="$t/stub:/run/current-system/sw/bin:/usr/bin:/bin"; export PATH
  before=$(ls -d /tmp/cros-nested-run-* 2>/dev/null | sort)
  out=$(sh "$REPO_ROOT/bin/cros-nested" 2>/dev/null)
  after=$(ls -d /tmp/cros-nested-run-* 2>/dev/null | sort)
  PATH="$SYS_PATH"; export PATH
  case "$out" in
    *"runtime_mode=private"*) : ;;
    *) not_ok "test_nested_private_runtime_dry_run" "private runtime not planned: $out"; rm -rf "$t"; return ;;
  esac
  case "$out" in
    *"pipewire=would-start"*) : ;;
    *) not_ok "test_nested_private_runtime_dry_run" "pipewire not planned: $out"; rm -rf "$t"; return ;;
  esac
  if [ "$before" != "$after" ]; then
    not_ok "test_nested_private_runtime_dry_run" "dry run created a runtime dir"
    rm -rf "$t"; return
  fi
  ok "test_nested_private_runtime_dry_run"
  rm -rf "$t"
}

test_nested_private_runtime_dry_run

test_nested_private_runtime_live() {
  t=$(new_tmp nestprivlive)
  if ! command -v dbus-daemon >/dev/null 2>&1 \
      || ! command -v dbus-send >/dev/null 2>&1; then
    N=$((N + 1)); PASS=$((PASS + 1))
    printf 'ok %d - %s # SKIP no dbus-daemon/dbus-send\n' "$N" "test_nested_private_runtime_live"
    rm -rf "$t"; return
  fi
  live_env "$t"
  nested_stub_session "$t/stub"
  syspath=$(fake_path_no_managers "$t" pipewire pipewire-pulse wireplumber)
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  # A nested run must never see the host runtime dir: the session gets a
  # private dir with only the host Wayland socket bridged in.
  WAYLAND_DISPLAY="wayland-9"; export WAYLAND_DISPLAY
  touch "$t/run/wayland-9"
  PIPEWIRE_REMOTE="unix:path=$t/run/host-pipewire"; export PIPEWIRE_REMOTE
  PULSE_SERVER="unix:$t/run/host-pulse"; export PULSE_SERVER
  PATH="$t/stub:$syspath"; export PATH
  sh "$REPO_ROOT/bin/cros-nested" >/dev/null 2>&1
  status=$?
  PATH="$SYS_PATH"; export PATH
  if [ "$status" != "3" ]; then
    not_ok "test_nested_private_runtime_live" "status $status, want stub status 3"
    rm -rf "$t"; return
  fi
  if ! wait_for "$t/stub/nested-session-stub.env"; then
    not_ok "test_nested_private_runtime_live" "session stub never ran"
    rm -rf "$t"; return
  fi
  run=$(sed -n 's/^XDG_RUNTIME_DIR=//p' "$t/stub/nested-session-stub.env")
  link=$(sed -n 's/^wayland_link=//p' "$t/stub/nested-session-stub.env")
  pwremote=$(sed -n 's/^PIPEWIRE_REMOTE=//p' "$t/stub/nested-session-stub.env")
  pulse=$(sed -n 's/^PULSE_SERVER=//p' "$t/stub/nested-session-stub.env")
  ping=$(sed -n 's/^bus_ping=//p' "$t/stub/nested-session-stub.env")
  case "$run" in
    "$t/run"|"(unset)"|"")
      not_ok "test_nested_private_runtime_live" "session kept the host runtime dir: $run"
      rm -rf "$t"; return ;;
  esac
  if [ "$link" != "$t/run/wayland-9" ]; then
    not_ok "test_nested_private_runtime_live" "wayland bridge is $link"
    rm -rf "$t"; return
  fi
  if [ "$pwremote" != "(unset)" ] || [ "$pulse" != "(unset)" ]; then
    not_ok "test_nested_private_runtime_live" "host audio env leaked: $pwremote $pulse"
    rm -rf "$t"; return
  fi
  if [ "$ping" != "ok" ]; then
    not_ok "test_nested_private_runtime_live" "private bus did not answer"
    rm -rf "$t"; return
  fi
  if [ -e "$run" ]; then
    not_ok "test_nested_private_runtime_live" "private runtime dir leaked: $run"
    rm -rf "$run" "$t"; return
  fi
  if [ -e "$t/stub/pipewire.pwenv" ]; then
    not_ok "test_nested_private_runtime_live" "pipewire started although missing"
  else
    ok "test_nested_private_runtime_live"
  fi
  rm -rf "$t"
}

test_nested_private_runtime_live

test_nested_private_runtime_opt_out() {
  t=$(new_tmp nestprivoff)
  if ! command -v dbus-daemon >/dev/null 2>&1 \
      || ! command -v dbus-send >/dev/null 2>&1; then
    N=$((N + 1)); PASS=$((PASS + 1))
    printf 'ok %d - %s # SKIP no dbus-daemon/dbus-send\n' "$N" "test_nested_private_runtime_opt_out"
    rm -rf "$t"; return
  fi
  live_env "$t"
  nested_stub_session "$t/stub"
  syspath=$(fake_path_no_managers "$t" pipewire pipewire-pulse wireplumber)
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  CROS_NESTED_PRIVATE_RUNTIME=0; export CROS_NESTED_PRIVATE_RUNTIME
  WAYLAND_DISPLAY="wayland-9"; export WAYLAND_DISPLAY
  PATH="$t/stub:$syspath"; export PATH
  sh "$REPO_ROOT/bin/cros-nested" >/dev/null 2>&1
  status=$?
  PATH="$SYS_PATH"; export PATH
  if [ "$status" != "3" ]; then
    not_ok "test_nested_private_runtime_opt_out" "status $status, want stub status 3"
    rm -rf "$t"; return
  fi
  run=$(sed -n 's/^XDG_RUNTIME_DIR=//p' "$t/stub/nested-session-stub.env")
  if [ "$run" = "$t/run" ]; then
    ok "test_nested_private_runtime_opt_out"
  else
    not_ok "test_nested_private_runtime_opt_out" "runtime dir $run, want $t/run"
  fi
  rm -rf "$t"
}

test_nested_private_runtime_opt_out

test_nested_pipewire_started_and_stopped() {
  t=$(new_tmp nestpw)
  if ! command -v dbus-daemon >/dev/null 2>&1 \
      || ! command -v dbus-send >/dev/null 2>&1; then
    N=$((N + 1)); PASS=$((PASS + 1))
    printf 'ok %d - %s # SKIP no dbus-daemon/dbus-send\n' "$N" "test_nested_pipewire_started_and_stopped"
    rm -rf "$t"; return
  fi
  live_env "$t"
  nested_stub_session "$t/stub"
  pipewire_stub "$t/stub" "pipewire"
  pipewire_stub "$t/stub" "pipewire-pulse"
  pipewire_stub "$t/stub" "wireplumber"
  syspath=$(fake_path_no_managers "$t" pipewire pipewire-pulse wireplumber)
  CROS_SESSION_BIN="$t/stub/nested-session-stub"; export CROS_SESSION_BIN
  CROS_NESTED_PIPEWIRE_TIMEOUT=1; export CROS_NESTED_PIPEWIRE_TIMEOUT
  WAYLAND_DISPLAY="wayland-9"; export WAYLAND_DISPLAY
  touch "$t/run/wayland-9"
  PATH="$t/stub:$syspath"; export PATH
  sh "$REPO_ROOT/bin/cros-nested" >/dev/null 2>&1
  status=$?
  PATH="$SYS_PATH"; export PATH
  if [ "$status" != "3" ]; then
    not_ok "test_nested_pipewire_started_and_stopped" "status $status, want stub status 3"
    rm -rf "$t"; return
  fi
  run=$(sed -n 's/^XDG_RUNTIME_DIR=//p' "$t/stub/nested-session-stub.env")
  for name in pipewire pipewire-pulse wireplumber; do
    if [ ! -f "$t/stub/$name.pwenv" ]; then
      not_ok "test_nested_pipewire_started_and_stopped" "$name never started"
      rm -rf "$t"; return
    fi
    seen=$(sed -n 's/^XDG_RUNTIME_DIR=//p' "$t/stub/$name.pwenv")
    if [ "$seen" != "$run" ] || [ "$run" = "$t/run" ]; then
      not_ok "test_nested_pipewire_started_and_stopped" "$name ran with $seen"
      rm -rf "$t"; return
    fi
    pid=$(sed -n 's/^pid=//p' "$t/stub/$name.pwenv")
    if kill -0 "$pid" 2>/dev/null; then
      not_ok "test_nested_pipewire_started_and_stopped" "$name pid $pid survived"
      kill "$pid" 2>/dev/null || true
      rm -rf "$t"; return
    fi
  done
  if [ -e "$run" ]; then
    not_ok "test_nested_pipewire_started_and_stopped" "private runtime dir leaked"
    rm -rf "$run"
  else
    ok "test_nested_pipewire_started_and_stopped"
  fi
  rm -rf "$t"
}

test_nested_pipewire_started_and_stopped

test_session_toolkit_env() {
  t=$(new_tmp toolkit); live_env "$t"
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  for want in "MOZ_ENABLE_WAYLAND=1" "QT_QPA_PLATFORM=wayland;xcb" \
      "GDK_BACKEND=wayland,x11" "SDL_VIDEODRIVER=wayland" \
      "_JAVA_AWT_WM_NONREPARENTING=1"; do
    if ! grep -q "^$want$" "$t/stub/chrome.env" 2>/dev/null; then
      not_ok "test_session_toolkit_env" "missing $want"
      rm -rf "$t"; return
    fi
  done
  # A user choice wins over the session default.
  rm -f "$t/stub/chrome.env"
  QT_QPA_PLATFORM="wayland"; export QT_QPA_PLATFORM
  sh "$SESSION_BIN" >/dev/null 2>&1
  wait_for "$t/stub/chrome.env" || true
  if grep -q "^QT_QPA_PLATFORM=wayland$" "$t/stub/chrome.env" 2>/dev/null; then
    ok "test_session_toolkit_env"
  else
    not_ok "test_session_toolkit_env" "user QT_QPA_PLATFORM overridden"
  fi
  rm -rf "$t"
}

test_session_toolkit_env

test_xwayland_waits_for_exo_accept() {
  t=$(new_tmp xwwait)
  if ! command -v python3 >/dev/null 2>&1; then
    N=$((N + 1)); PASS=$((PASS + 1))
    printf 'ok %d - %s # SKIP no python3\n' "$N" "test_xwayland_waits_for_exo_accept"
    rm -rf "$t"; return
  fi
  live_env "$t"
  stub_recorder "$t/stub" "xwayland-satellite"
  # Chrome outlives the satellite startup so the assertion is not a race
  # with the session teardown killing the supervisor first.
  cat >"$t/stub/chrome" <<'EOF'
#!/bin/sh
sleep 2
exit 0
EOF
  chmod +x "$t/stub/chrome"
  CROS_XWAYLAND="auto"; export CROS_XWAYLAND
  CROS_EXO_SOCKET_TIMEOUT="2"; export CROS_EXO_SOCKET_TIMEOUT
  PATH="$t/stub:/run/current-system/sw/bin:/usr/bin:/bin"; export PATH
  # A stale socket file that refuses connections must not start the
  # satellite: connecting too early exits NoCompositor on the device.
  touch "$t/run/exo-wayland-0"
  sh "$SESSION_BIN" >/dev/null 2>&1
  if [ -e "$t/stub/xwayland-satellite.env" ]; then
    not_ok "test_xwayland_waits_for_exo_accept" "satellite started on a dead socket"
    PATH="$SYS_PATH"; export PATH; rm -rf "$t"; return
  fi
  # A socket that accepts starts it.
  rm -f "$t/run/exo-wayland-0"
  python3 - "$t/run/exo-wayland-0" >>"$t/python.log" 2>&1 <<'EOF' &
import socket, sys, time
listener = socket.socket(socket.AF_UNIX)
listener.bind(sys.argv[1])
listener.listen(5)
time.sleep(30)
EOF
  listener=$!
  sleep 1
  sh "$SESSION_BIN" >/dev/null 2>&1
  kill "$listener" 2>/dev/null || true
  wait "$listener" 2>/dev/null || true
  PATH="$SYS_PATH"; export PATH
  if [ -e "$t/stub/xwayland-satellite.env" ]; then
    ok "test_xwayland_waits_for_exo_accept"
  else
    not_ok "test_xwayland_waits_for_exo_accept" "satellite never started on live socket"
  fi
  rm -rf "$t"
}

test_xwayland_waits_for_exo_accept

test_xwayland_restarts_and_gives_up() {
  t=$(new_tmp xwrestart)
  live_env "$t"
  # Satellite stub: counts invocations, always fails fast.
  cat >"$t/stub/xwayland-satellite" <<'EOF'
#!/bin/sh
printf 'run\n' >>"${CROS_STUB_OUT:?}/xwayland-satellite.calls"
exit 1
EOF
  chmod +x "$t/stub/xwayland-satellite"
  # Chrome stub that outlives the restarts so they are observable.
  cat >"$t/stub/chrome" <<'EOF'
#!/bin/sh
sleep 5
exit 0
EOF
  chmod +x "$t/stub/chrome"
  CROS_XWAYLAND="auto"; export CROS_XWAYLAND
  CROS_EXO_SOCKET_TIMEOUT="0"; export CROS_EXO_SOCKET_TIMEOUT
  CROS_XWAYLAND_MAX_QUICK_RESTARTS="2"; export CROS_XWAYLAND_MAX_QUICK_RESTARTS
  PATH="$t/stub:/run/current-system/sw/bin:/usr/bin:/bin"; export PATH
  sh "$SESSION_BIN" >/dev/null 2>&1
  PATH="$SYS_PATH"; export PATH
  calls=$(wc -l <"$t/stub/xwayland-satellite.calls" 2>/dev/null | tr -d '[:space:]')
  case "$calls" in
    ""|"0"|"1")
      not_ok "test_xwayland_restarts_and_gives_up" "satellite ran $calls time(s), want restarts"
      rm -rf "$t"; return ;;
  esac
  if [ "$calls" != "2" ]; then
    not_ok "test_xwayland_restarts_and_gives_up" "satellite ran $calls times, want exactly 2 then give up"
    rm -rf "$t"; return
  fi
  if grep -q "giving up" "$t/log/xwayland-satellite.log" 2>/dev/null; then
    ok "test_xwayland_restarts_and_gives_up"
  else
    not_ok "test_xwayland_restarts_and_gives_up" "no give-up in satellite log"
  fi
  rm -rf "$t"
}

test_xwayland_restarts_and_gives_up

printf '1..%d\n' "$N"
printf '# pass=%d fail=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]




