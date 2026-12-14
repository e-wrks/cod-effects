#!/usr/bin/env bash
# Compare the original failure cases with a completed choice and a failing defer.
set -euo pipefail
repo=$(realpath "${1:?usage: boundaries.sh /path/to/built/cod-seed}")
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-boundaries.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
rev=42e65aef05a26a0fd9f1d69b75375d1f04a6dcca
rules=workloads/level-3/transfer-manifest/authoring/reject
git -C "$repo" archive "$rev" booter/library "$rules" | tar -xC "$stage"
mkdir "$stage/bin" "$stage/lib"
cp "$repo/build/checked/bin/cod-booter" "$stage/bin/"
ln -s "$repo/.deps/llvm/bin/clang" "$stage/bin/clang"
ln -s "$repo/build/lib/libcod-runtime.a" "$stage/lib/libcod-runtime.a"
ln -s "$stage/booter/library" "$stage/lib/cod"
cd "$stage/$rules"
check_boundaries() {
    "$stage/bin/cod-booter" --check-declarations Boundaries.cod
    "$stage/bin/cod-booter" --run Boundaries.cod > "$stage/actual"
    diff -u <(printf '%s\n' "$@") "$stage/actual"
}
check_boundaries 31 32 31 33 17 41
patch -s --fuzz=0 -p1 < "$here/boundaries.diff"
check_boundaries 10 31 32 31 34 17 41
echo 'Matched choice, rejection, cleanup and restoration'
