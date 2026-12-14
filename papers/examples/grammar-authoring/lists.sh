#!/usr/bin/env bash
# Use a private copy of the tagged library and the matching checked SDK.
set -euo pipefail
repo=$(realpath "${1:?pass the path to a built cod-seed checkout}")
here=$(dirname "$(realpath "$0")")
base=d1b01a664b1e607550512e3cf616690217733445
work=workloads/level-3/fixity-expressions
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-authoring.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cd "$stage"
export TMPDIR=$stage
ulimit -s 65536
git -C "$repo" archive "$base" booter/library booter/shared booter/native booter/cod "$work" | tar -x
mkdir bin lib
cp "$repo/build/checked/bin/cod-booter" bin/
ln -s "$repo/.deps/llvm/bin/clang" bin/clang
ln -s ../booter/library lib/cod
cp "$here"/{Trace.cod,Trace.hs,arguments.cost} "$work/"

build_cod() {
    local main=$1
    bin/cod-booter --check-declarations "$work/$main.cod"
    bin/cod-booter "$work/$main.cod" "$main.o"
    bin/clang -O1 -Wl,--gc-sections -ffunction-sections -fdata-sections \
        -Ibooter/shared -Ibooter/shared/include -I"$repo/build/first" \
        "$main.o" "$repo/build/first/cod_providers.c" booter/native/{path,source,source_use}_provider.c \
        "$repo/build/lib/libcod-runtime.a" -o "$main"
}
compare() {
    local policy=$1 rejected=$2
    sed 's/^module Main (main) where/module Main where/' "$work/Reference.hs" > Main.hs
    ghc -v0 -O0 -Wall -Werror -package megaparsec-9.8.3 -package parser-combinators-1.3.0 \
        -outputdir "$policy" -main-is Trace.main Main.hs "$work/Trace.hs" -o reference
    (cd "$work" && "$stage/reference") > "$policy.hs.out"
    build_cod Trace
    (cd "$work" && timeout 20s "$stage/Trace") > "$policy.cod.out"
    diff -u "$policy.hs.out" "$policy.cod.out"
    # Check the rejected declarations independently of agreement between the readers.
    LC_ALL=C awk -v rejected="$rejected" '
        NR == FNR { start[++rows] = bytes; name[rows] = $2; bytes += length($0) + 1; next }
        FNR == 1 { errors = $1; next }
        FNR <= 2 * errors + 1 && FNR % 2 == 0 {
            while (line < rows && start[line + 1] <= $1) line++
            failed = failed (failed ? " " : "") name[line]
        }
        FNR == 2 * errors + 2 {
            print errors " recovered, " $1 " published. Rejected " failed
            ok = (failed == rejected && errors + $1 == rows)
        }
        END { exit !ok }
    ' "$work/arguments.cost" "$policy.cod.out"
    echo "$policy passed"
}
compare strict "last nested space strict outer inner reject reverse pair reused first double another broken unclosed operand"
patch -s -p1 --fuzz=0 < "$here/library.diff"
build_cod IndexedCosts
(cd "$work" && timeout 45s "$stage/IndexedCosts") > costs.out
diff -u <(printf '1\n%.0s' {1..25}) costs.out
echo '25 original cost observations passed'
patch -s -p1 --fuzz=0 < "$here/grammar.diff"
compare mixed "strict reject reverse reused first double another broken unclosed operand"
