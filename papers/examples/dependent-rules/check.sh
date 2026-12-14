#!/usr/bin/env bash
# Supply a local cod-seed repository containing the round-two revision.
set -euo pipefail
repo=$(realpath "${1:?usage: check.sh /path/to/cod-seed [path/to/cod-booter]}")
if [[ $# -ge 2 ]]; then booter=$(realpath "$2"); fi
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-dependent.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
rev=16e6c8ef4ef45ce07109890c087a9f0ba60be8ce
path=workloads/level-3/transfer-manifest
git -C "$repo" archive "$rev" "$path" | tar -xC "$stage"
cd "$stage/$path"
patch -s -p1 --fuzz=0 < authoring/limits.diff
# Export the existing rules for the observer. No production is edited.
sed -i 's/^module Main (main) where$/module Reference where/' Reference.hs
ghc -v0 -Wall -Werror -O0 -package megaparsec-9.8.3 -outputdir "$stage" \
    "$here/Probe.hs" -o "$stage/probe"
"$stage/probe" > "$stage/observed"
diff -u "$here/probe.expected" "$stage/observed"
echo "Dependent rule observations matched"

if [[ $# -ge 2 ]]; then
    # Isolate the public API under test from later edits to the live SDK.
    trial=ae03dd3819535086a71cdb45dd2d9ca8314c6a54
    mkdir "$stage/bin" "$stage/lib"
    git -C "$repo" archive "$trial" booter/library | tar -xC "$stage"
    cp "$booter" "$stage/bin/cod-booter"
    ln -s "$stage/booter/library" "$stage/lib/cod"
    ln -s "$(dirname "$booter")/clang" "$stage/bin/clang"
    ln -s "$(dirname "$booter")/../lib/libcod-runtime.a" "$stage/lib/libcod-runtime.a"
    booter=$stage/bin/cod-booter
    "$booter" --check-declarations "$here/Rewind.cod"
    "$booter" --run "$here/Rewind.cod" > "$stage/rewind"
    diff -u <(printf '%s\n' 99 0 1 1) "$stage/rewind"
    echo "CoD exit and rewind observations matched"

    # This comparison exercises the fresh alternative at ae03dd3.
    "$booter" --check-declarations "$here/Alternative.cod"
    "$booter" --run "$here/Alternative.cod" > "$stage/alternative"
    diff -u <(printf '%s\n' 1 0 1 1) "$stage/alternative"
    echo "CoD alternative entry observations matched"
fi
