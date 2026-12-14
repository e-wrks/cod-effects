#!/usr/bin/env bash
# Replay the two-offset variant in an archive of the operator reader.
set -euo pipefail
repo=$(realpath "${1:?usage: offsets.sh /path/to/built/cod-seed}")
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-offsets.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
reader=workloads/level-3/operator-declarations
rev=ae03dd3819535086a71cdb45dd2d9ca8314c6a54
git -C "$repo" archive "$rev" booter "$reader" | tar -xC "$stage"
ln -s "$repo/build" "$stage/build"
ln -s "$repo/.deps" "$stage/.deps"
patch -s -p1 --fuzz=0 -d "$stage/$reader" < "$here/offsets.diff"
bash "$stage/$reader/check.sh" "$here/../grammar-authoring"
