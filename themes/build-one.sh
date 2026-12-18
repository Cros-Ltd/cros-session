#!/bin/sh
# build-one.sh: run one theme generator (meson custom_target helper).
# Usage: build-one.sh <python> <gen.py> <outdir> <stamp> [gen args...]
set -eu
py="$1"; gen="$2"; out="$3"; stamp="$4"; shift 4
rm -rf "$out"
"$py" "$gen" --out "$out" "$@"
: >"$stamp"
