#!/usr/bin/env bash
# Observe whether a rejected count or a short body reaches a user mapper.
# Reproduce the pinned action experiment, including its failure behavior.
set -euo pipefail
repo=$(realpath "${1:?supply the cod-seed repository}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
rev=f4a54cc44467f8a319ca8a7ad384979fef369979
d=workloads/level-3
export PATH="$repo/.deps/llvm/bin:$PATH"
ulimit -s 65536
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT

git -C "$repo" show "$rev:$d/transfer-manifest/ManifestTokens.cod" > "$work/ManifestTokens.cod"
git -C "$repo" show "$rev:$d/transfer-manifest/authoring/reject/Reject.cod" > "$work/Reject.cod"
git -C "$repo" show "$rev:$d/declarative/Payload.cod" | sed '/^trial("/,$d' > "$work/driver"
git -C "$repo" show "$rev:$d/declarative/Map.cod" > "$work/total"
cd "$work"

observe() {
    local input=$1 limit=$2 expected=$3 status=0
    cp driver Check.cod
    printf 'trial("%s", %s);\n' "$input" "$limit" >> Check.cod
    "$booter" --check-declarations Check.cod
    "$booter" --run Check.cod > out 2>&1 || status=$?
    printf '%s limit %s, status %s\n' "$input" "$limit" "$status"
    if [[ $expected == mapper ]]; then
        # Distinguish entry into this mapper from a parser or driver failure.
        if [[ $status != 70 ]] || ! grep -q 'Map.cod:.*unhandled CoD exception 13' out; then
            cat out >&2
            exit 1
        fi
    else
        [[ $status == 0 ]] || { cat out >&2; exit 1; }
        diff -u <(printf '%s\n' "$expected") out
    fi
}

# The original mapper accepts every length. Only the successful run publishes.
cp total Map.cod
observe '4:ABCD' 65535 $'2\n1\n2\n6'
observe '4:ABCD' 3 $'0\n0\n99\n99'
observe '2:x' 3 $'0\n1\n99\n99'

# Every successful payload in this three-input experiment has positive length.
sed 's/return size ==/assert size > 0:UInt64; return size ==/' total > Map.cod
observe '4:ABCD' 65535 $'2\n1\n2\n6'
observe '4:ABCD' 3 mapper
observe '2:x' 3 mapper
