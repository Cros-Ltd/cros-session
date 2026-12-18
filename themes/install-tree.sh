#!/bin/sh
# install-tree.sh: install one generated theme tree (meson install helper).
# Usage: install-tree.sh <stamp> <outdir-name> <src-subdir> <dest-subdir>
# Copies <builddir>/<outdir-name>/<src-subdir>/. to $prefix/<dest-subdir>/.
# The stamp argument only orders the install after the generating target.
set -eu
stamp="$1"; sub="$2"; srcsub="$3"; dest="$4"
build_root="${MESON_BUILD_ROOT:-$(dirname -- "$stamp")}"
srcdir="$build_root/$sub/$srcsub"
prefix="${MESON_INSTALL_DESTDIR_PREFIX:-/usr/local}"
mkdir -p "$prefix/$dest"
cp -a "$srcdir/." "$prefix/$dest/"
