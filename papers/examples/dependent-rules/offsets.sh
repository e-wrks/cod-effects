#!/usr/bin/env bash
# Replay the two-offset variant on a private copy of the operator reader.
set -euo pipefail
repo=$(realpath "${1:?usage: offsets.sh /path/to/built/cod-seed}")
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-offsets.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
reader=workloads/level-3/operator-declarations
level=workloads/level-3
mkdir -p "$stage/$level"
cp -R "$repo/$reader" "$stage/$reader"
cp -R "$repo/$level/parser-backtracking" "$stage/$level/parser-backtracking"
for item in build .deps booter; do ln -s "$repo/$item" "$stage/$item"; done
patch -s -p1 --fuzz=0 -d "$stage/$reader" < "$here/offsets.diff"
bash "$stage/$reader/check.sh" "$here/../grammar-authoring"
