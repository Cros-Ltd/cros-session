# Cros session: scripts, session data and the lock-screen password check.
project('cros-session', 'c',
  version: '0.1.0',
  license: 'BSD-3-Clause',
  meson_version: '>= 0.56.0',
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
  'bin/cros-open-url',
  'bin/cros-open-folder',
  install_dir: get_option('bindir'),
  install_mode: 'rwxr-xr-x')

datadir = get_option('datadir')
sysconfdir = get_option('sysconfdir')
prefix = get_option('prefix')

install_data('data/wayland-sessions/cros.desktop',
  install_dir: datadir / 'wayland-sessions')
install_data('data/cros.portal',
  install_dir: datadir / 'xdg-desktop-portal' / 'portals')
install_data('data/xdg/xdg-desktop-portal/cros-portals.conf',
  install_dir: datadir / 'cros' / 'xdg' / 'xdg-desktop-portal')
install_data('data/xdg/xdg-desktop-portal/cros-portals.conf',
  install_dir: datadir / 'xdg-desktop-portal')
install_data('data/xdg/cros-mimeapps.list',
  install_dir: datadir / 'cros' / 'xdg')
install_data('data/features.conf',
  install_dir: sysconfdir / 'cros')
install_data('data/50-cros-environment.conf',
  install_dir: prefix / 'lib' / 'environment.d')
install_data('data/cros-lock.pam',
  install_dir: sysconfdir / 'pam.d',
  rename: 'cros-lock')
install_data('data/applications/cros-browser.desktop',
  'data/applications/cros-files.desktop',
  install_dir: datadir / 'applications')
install_data('data/cros-Xresources',
  install_dir: datadir / 'cros')

sh = find_program('sh')
test('test_session', sh,
  args: [meson.current_source_dir() / 'tests' / 'test_session.sh'],
  timeout: 300)
