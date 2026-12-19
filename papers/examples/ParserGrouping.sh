#!/usr/bin/env bash
# Different diagnostic rules require distinct expectations.
set -euo pipefail
repo=$(realpath "${1:?supply a built cod-seed checkout}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
here=$(dirname "$(realpath "$0")")
work=$(mktemp -d "${TMPDIR:-/tmp}/parser-grouping.XXXXXXXX")
trap 'rm -r -- "$work"' EXIT
export TMPDIR="$work"
git -C "$repo" show 0394eb64cc8628640fe8241e5b6e50d485c1c99a:workloads/level-3/declarative/Grouping.hs > "$work/Grouping.hs"
ghc -v0 -O0 -Wall -Werror -package megaparsec-9.8.3 -outputdir "$work" "$work/Grouping.hs" -o "$work/grouping"
"$work/grouping" > "$work/reference"
diff -u <(printf '%s\n' '(1,1,"r")' '(1,1,"r")' '(1,2,"!")') "$work/reference"
bash "$here/check-choice.sh" "$repo" "$booter" "$here/Grouping.cod" > "$work/observed"
python3 - "$work/observed" <<'PY'
from pathlib import Path
import sys

values = iter(map(int, Path(sys.argv[1]).read_text().split()))
for arm, expected in [("miss", (0, 2, "!")), ("empty", (0, 0, "my")), ("consume", (1, 1, "y"))]:
    for grouping in ["left", "right"]:
        cursor, offset = next(values), next(values)
        items = []
        while (item := next(values)) != 0:
            items.append(chr(item))
        tokens = "".join(sorted(items))
        observed = cursor, offset, tokens
        if observed != expected:
            sys.exit(f"{arm} {grouping} gave {observed}, expected {expected}")
    print(f"Both pcl groupings with {arm} gave {expected}")
if next(values, None) is not None:
    sys.exit("unexpected extra result")
PY
