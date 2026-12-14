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
git -C "$repo" archive "$base" booter/library booter/shared booter/native booter/cod "$work" workloads/level-3/authored-operators/FormulaTokens.cod | tar -x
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

# Reuse the mixed list grammar under a composed declaration head.
patch -s -p1 --fuzz=0 < "$here/infix.diff"
cp "$here/infix.cost" "$work/arguments.cost"
# Keep the test-only tree walkers shallow. Exercise 32 nested calls plus
# 32 right operands here, leaving native depth measurements to round one.
python3 - <<'PY' >> "$work/arguments.cost"
print("let deep = " + "f(strict(" * 16 + "a ^ " * 32 + "b" + "),)" * 16)
PY
python3 "$here/expand.py" > "$work/Heads.cod"
compare left "committed(x) missing()"
sed -i 's/fresh_cost_grammar(64:UInt64, false/fresh_cost_grammar(64:UInt64, true/' "$work/Trace.cod"
sed -i 's/flipped = False/flipped = True/' "$work/Trace.hs"
compare right "committed(x) missing()"
if cmp -s left.cod.out right.cod.out; then
    echo 'fixity change did not change the trace' >&2
    exit 1
fi

# An intentionally over-wide attempt must blame the earlier opening token.
sed 's/trying(named <[*] opener) <[*] closer/trying(named <* opener <* closer)/' \
    "$here/Heads.cod.in" > Heads.cod.in
cp "$here/expand.py" .
python3 expand.py > "$work/Heads.cod"
sed -i 's/try (named <[*] opener) <[*] closer/try (named <* opener <* closer)/' "$work/Reference.hs"
compare wide "committed(x) missing()"
open=$(LC_ALL=C grep -boF '(x)' "$work/arguments.cost" | cut -d: -f1)
diff -u <(printf '%s\n' "$((open+1))" 3) <(sed -n '2,3p' right.cod.out)
diff -u <(printf '%s\n' "$open" 4) <(sed -n '2,3p' wide.cod.out)
diff -u <(tail -n +4 right.cod.out) <(tail -n +4 wide.cod.out)
echo 'widening the attempt moved one diagnostic and left all accepted trees intact'

# Remove the name capture from one alternative in each source.
sed 's/bind [*]> name/bind/' "$here/Heads.cod.in" > Heads.cod.in
python3 expand.py > "$work/Heads.cod"
if bin/cod-booter --check-declarations "$work/Heads.cod" >bad-cod.log 2>&1; then
    echo 'CoD accepted a marker as a name rule' >&2
    exit 1
fi
grep -m1 'Heads.cod:.*error:' bad-cod.log
sed 's/bind [*]> name/bind/' "$work/Reference.hs" > Main.hs
if ghc -v0 -fforce-recomp -fno-code -package megaparsec-9.8.3 -package parser-combinators-1.3.0 Main.hs >bad-hs.log 2>&1; then
    echo 'Haskell accepted a marker as a name rule' >&2
    exit 1
fi
grep -m1 'ByteString' bad-hs.log
echo 'both rejected the mismatched alternative'

# Report direct frontend support separately from expansion.
cp "$here/Heads.cod.in" "$work/Heads.cod"
if bin/cod-booter --check-declarations "$work/Heads.cod" >infix.log 2>&1; then
    echo 'This booter accepts the infix declarations. Repeat the traces without expansion.'
else
    grep -m1 'Heads.cod:.*error:' infix.log
    echo 'Direct infix checking is still unavailable on this booter.'
fi
