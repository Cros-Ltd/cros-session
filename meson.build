# Cros session: scripts, session data and the lock-screen password check.
project('cros-session', 'c',
  version: '0.1.0',
  license: 'BSD-3-Clause',
  meson_version: '>= 0.57.0',
  default_options: ['c_std=c11', 'warning_level=2'])

cc = meson.get_compiler('c')
pam_lib = cc.find_library('pam', required: true)
if not cc.has_header('security/pam_appl.h')
  error('PAM headers not found (security/pam_appl.h)')
endif

executable('cros-unlock-check',
  'unlock/cros-unlock-check.c',
  dependencies: pam_lib,
  install: true)

install_data(
  'bin/cros-session',
  'bin/cros-shell',
  'bin/cros-nested',
  'bin/cros-open-url',
  'bin/cros-open-folder',
  install_dir: get_option('bindir'),
  install_mode: 'rwxr-xr-x')

datadir = get_option('datadir')
sysconfdir = get_option('sysconfdir')
prefix = get_option('prefix')

install_data('data/wayland-sessions/cros.desktop',
  install_dir: datadir / 'wayland-sessions')
# Only the session overlay copy: the live portals.conf (XDG_CONFIG_DIRS).
# The backend's .portal file and the datadir copies belong to cros-helpers'
# portal install (same paths, backend-owned content).
install_data('data/xdg/xdg-desktop-portal/cros-portals.conf',
  install_dir: datadir / 'cros' / 'xdg' / 'xdg-desktop-portal')
install_data('data/xdg/cros-mimeapps.list',
  install_dir: datadir / 'cros' / 'xdg')
install_data('data/features.conf',
  install_dir: sysconfdir / 'cros')
install_data('data/50-cros-environment.conf',
  install_dir: prefix / 'lib' / 'environment.d')
install_data('data/cros-lock.pam',
  install_dir: sysconfdir / 'pam.d',
  rename: 'cros-lock')
# No browser entry: Cros ships no browser of its own, and a .desktop
# claiming http(s) would loop cros-open-url back into itself through
# xdg-open. Links open in the distro default browser.
install_data('data/applications/cros-files.desktop',
  install_dir: datadir / 'applications')
install_data('data/cros-Xresources',
  install_dir: datadir / 'cros',
  rename: 'Xresources')

install_data('services/systemd/cros-session.target',
  install_dir: prefix / 'lib' / 'systemd' / 'user')
install_data('services/dinit/cros-session',
  install_dir: datadir / 'cros' / 'services' / 'dinit')
install_data('services/runit/cros-session/run',
  install_dir: datadir / 'cros' / 'services' / 'runit' / 'cros-session',
  install_mode: 'rwxr-xr-x')
install_data('README.md',
  'docs/services.md',
  'docs/environment.md',
  'docs/session-checks.md',
  install_dir: datadir / 'doc' / 'cros-session')

sh = find_program('sh')
test('test_session', sh,
  args: [meson.current_source_dir() / 'tests' / 'test_session.sh'],
  timeout: 300)

# Themes: generated at build time from the bundled generators.
python = find_program('python3')
build_one = files('themes/build-one.sh')
install_tree = files('themes/install-tree.sh')

install_data('themes/cros-themes/cros-theme-apply',
  install_dir: get_option('bindir'),
  install_mode: 'rwxr-xr-x')

cros_themes = custom_target('cros-themes-data',
  output: 'cros-themes.stamp',
  command: [build_one, python,
    files('themes/cros-themes/gen_cros_themes.py'),
    '@OUTDIR@' / 'cros-themes-out', '@OUTPUT@'],
  build_by_default: true)
meson.add_install_script(install_tree, cros_themes,
  'cros-themes-out', 'share', datadir)

chromium_src = get_option('chromium-src')
if chromium_src != ''
  cros_icons = custom_target('cros-icons-data',
    output: 'cros-icons.stamp',
    command: [build_one, python,
      files('themes/cros-icon-theme/gen_cros_icons.py'),
      '@OUTDIR@' / 'cros-icons-out', '@OUTPUT@',
      '--src', chromium_src],
    build_by_default: true)
  meson.add_install_script(install_tree, cros_icons,
    'cros-icons-out', '.', datadir / 'icons')
else
  message('chromium-src not set: CrosIcons theme skipped (needs a Chromium tree)')
endif
