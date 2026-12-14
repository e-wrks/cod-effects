#!/usr/bin/env bash
# Optional arguments are the two CoD readers, before and after the grammar edit.
set -euo pipefail
if [[ $# != 0 && $# != 2 ]]; then
    echo "usage: $0 [cod-before cod-after]" >&2
    exit 2
fi
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-operators.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
build() {
    ghc -v0 -Wall -Werror -O0 -package megaparsec-9.8.3 -outputdir "$stage/$1" \
        "$stage/Operators.hs" -o "$stage/reader-$1"
}
check() {
    local reader=$1 name=$2 version=$3
    "$reader" "$here/live.input" "$here/fresh.input" > "$stage/files.out"
    diff -u "$here/operators.expected" "$stage/files.out"
    "$reader" "$here/edit.input" > "$stage/edit.out"
    diff -u "$here/$version.expected" "$stage/edit.out"
    echo "$name $version matched all three inputs"
}
cp "$here/Operators.hs" "$stage/"
build before
check "$stage/reader-before" Megaparsec before
patch -s -d "$stage" -p1 --fuzz=0 < "$here/inherit.diff"
build after
check "$stage/reader-after" Megaparsec after
if (( $# )); then
    check "$1" CoD before
    check "$2" CoD after
fi
