#!/usr/bin/env bash
# Replay the measurements in Composable Parsing in CoD on Linux x86-64.
# Standard output is CSV. All workload edits stay in the temporary directory.
set -euo pipefail
repo=$(realpath "${1:?supply the path to a built cod-seed checkout}")
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/parsing-replay.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
export TMPDIR=$stage
ulimit -s 65536
ulimit -c 0
cd "$repo"
driver=build/checked/bin/cod-booter
expr=workloads/level-3/fixity-expressions
manifest=workloads/level-3/transfer-manifest
case ${2:-depth} in
    depth)
        batch() {
            local series=$1 variant=$2
            shift 2
            bash "$expr/depth.sh" "$variant" "$@" |
                awk -v prefix="$series,$variant," '
                    NR == 1 { if (prefix == "1,current,") print "series,implementation," $0; next }
                    { print prefix $0 }'
        }
        for series in 1 2 3 4 5; do
            order=(current handwritten)
            if ((series % 2 == 0)); then order=(handwritten current); fi
            for variant in "${order[@]}"; do
                REPEATS=5 STACK_KIB=65536 batch "$series" "$variant" 1000
            done
        done
        REPEATS=3 STACK_KIB=512 batch depth current 8 64 1000 100000
        ;;
    count)
        "$driver" "$manifest/CheckByteCount.cod" "$stage/count.o"
        .deps/llvm/bin/clang -O1 -Wl,--wrap=printf -Wl,--gc-sections "$stage/count.o" \
            "$manifest/observe_count.c" build/lib/libcod-runtime.a -o "$stage/count"
        echo series,direct_ns,repeated_ns,repeated_again_ns,direct_again_ns
        for sample in {1..5}; do "$stage/count" | sed 's/^/regular,/'; done
        ;;
    recovery)
        mkdir -p "$stage/workloads/level-3"
        ln -s "$repo"/{.deps,booter,build} "$stage/"
        cp -r "$expr" "$stage/$expr"
        patch -s --fuzz=0 -d "$stage/$expr" -p1 < "$here/ParsingRecovery.diff"
        bash "$stage/$expr/reader/check.sh"
        ;;
    *) echo 'Choose depth, count or recovery.' >&2; exit 2 ;;
esac
