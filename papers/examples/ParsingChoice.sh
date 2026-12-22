#!/usr/bin/env bash
# Use the bundled pcl in a built cod-seed checkout. No Haskell packages needed.
set -euo pipefail
repo=$(realpath "${1:?supply the path to cod-seed}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
here=$(dirname "$(realpath "$0")")
work=$(mktemp -d "${TMPDIR:-/tmp}/pcl-choice.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
export TMPDIR=$work
ulimit -s 65536
run() {
    bash "$here/check-choice.sh" "$repo" "$booter" "$1" | paste -sd ' ' -
}
# Treat expectations as sets. A rearrangement of the two items is invisible.
prefix=$(run "$here/PrefixChoice.cod")
python3 - "$prefix" <<'PYTHON'
import sys
stream = iter(map(int, sys.argv[1].split()))

def take(n):
    return tuple(next(stream) for _ in range(n))

def check(expected):
    found = take(len(expected))
    if found != expected:
        sys.exit(f"Observed {found}, expected {expected}")

def failure(offset, expected):
    check((0, offset, offset))
    tokens = {bytes(take(next(stream))) for _ in range(2)}
    if tokens != expected:
        sys.exit(f"Expected {expected}, got {tokens}")

for form in ("whole", "split", "cut"):
    check((1, 2))  # ac
    if form == "whole":
        failure(0, {b"ab", b"ac"})
    else:
        failure(1, {b"b", b"c"})
    if form == "cut":
        failure(1, {b"b", b"c"})
    else:
        check((900, 1, 0))  # ax retries at entry
if next(stream, None) is not None:
    sys.exit("Unexpected parser entry")
print("Prefix checks passed for ac and ax")
PYTHON

# Compare child visits even when the final cursor and delivered values agree.
uncut='101 103 104 0 101 103 2 101 102 103 104 0 101 102 1 4 0'
early='101 41 9 101 41 22 101 102 41 40 101 102 1 1 3'
chosen='101 41 9 101 103 2 101 102 41 40 101 102 1 2 2'
for arm in left right; do
    source="$here/FrameChoice.cod"
    if [[ $arm == right ]]; then
        sed 's/frame <|> alias <|> raw/frame <|> (alias <|> raw)/' "$source" > "$work/Right.cod"
        source="$work/Right.cod"
    fi
    frames=$(run "$source")
    diff -u <(echo "$uncut $early $chosen") <(echo "$frames")
    echo "Frame choice ($arm): $frames"
done

for name in Crossing BoundCleanup; do
    if [[ $name == Crossing ]]; then
        expected='9 1 2 3 0 9 1 2 3 41 9 1 2 3 4 1'
    else
        expected='1 2 0 1 51 52 41 1 2 51 52 41 1 2 3 51 52 41'
    fi
    calls=$(run "$repo/workloads/level-3/parser-authoring/$name.cod")
    diff -u <(echo "$expected") <(echo "$calls")
    echo "$name: $calls"
done
