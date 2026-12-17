#!/usr/bin/env bash
# Isolate overload selection. A winning marker cannot establish how a
# composed action behaves or which operations its result still supports.
set -euo pipefail
repo=$(realpath "${1:?supply the cod-seed repository}")
mode=${3:-baseline}
case "$mode" in baseline|candidate) ;; *) echo 'expected baseline or candidate' >&2; exit 2 ;; esac
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
ref=61a41fced03af18a5d2902fd05635bcc14c53747
export PATH="$repo/.deps/llvm/bin:$PATH"
ulimit -s 65536
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
git -C "$repo" archive "$ref:workloads/level-2/knowhow/seals" | tar -xC "$work"
cd "$work"

# The marker identifies the selected path. No body tests for an implementation.
cat > base <<'COD'
export func route(a:const A in L, b:const B in R) -> UInt64
    where [A, B, CrossEq[A,B], const owner L, const owner R] { return 1:UInt64 }
COD
cat > both <<'COD'
export func route(a:const A in L, b:const B in R) -> UInt64
    where [A, B, CrossEq[A,B], CrossComparable[A,B], const owner L, const owner R] { return 3:UInt64 }
COD
cat > header <<'COD'
using "./Equality.cod" CrossEq
using "ordering" CrossComparable
COD
cat > Input.cod <<'COD'
using "./Seals.cod" { ScannedSeal, ManifestSeal, CrossEq as SealEquality }
using "./Route.cod" route
using symbol "std:io" @print

region Scanner { ref scan:ScannedSeal }
region Manifest { ref seal:ManifestSeal }

func check() -> UInt64 {
    own region reader:Scanner <- make region {
        scan = make ScannedSeal { serial <- 16:UInt64 }
    };
    own region ledger:Manifest <- make region {
        seal = make ManifestSeal { serial <- 17:UInt64 }
    };
    return route(reader.scan, ledger.seal)
}
behave @print(check());
COD
sed '1i using "./Compare.cod" CrossComparable as SealOrder' Input.cod > OrderedInput.cod

sed 's/CrossEq\[A,B\], //; s/return 3:/return 2:/' both > order

test_family() {
    local driver=$1 want=$2 cmd actual rc
    shift 2
    cat header "$@" > Route.cod
    printf '%-14s %-20s' "$driver" "$*"
    for cmd in --check-declarations --run; do
        rc=0
        "$booter" "$cmd" "$driver.cod" > observation 2>&1 || rc=$?
        if ((rc == 0)); then
            actual=ok
            if [[ $cmd == --run ]]; then actual=$(cat observation); fi
        elif ((rc == 1 || rc == 2)) && grep -Fq "$driver.cod:" observation; then
            if grep -Fq 'generic call instantiation is outside the supported compiler profile' observation; then
                actual=limit
            elif grep -Fq 'no selected knowhow implementation' observation; then
                actual=missing
            elif grep -qi 'ambig' observation; then
                actual=ambiguous
            else cat observation >&2; exit 1; fi
        else cat observation >&2; exit 1; fi
        printf ' %s' "$actual"
        if [[ $cmd == --check-declarations && $want == [12345] ]]; then
            [[ $actual == ok ]] || { cat observation >&2; exit 1; }
        elif [[ $actual != "$want" ]]; then
            echo " expected $want" >&2; cat observation >&2; exit 1
        fi
    done
    printf '\n'
}

trial() {
    local driver=$1 want=$2
    shift 2
    if [[ $mode == baseline ]]; then want=limit; fi
    test_family "$driver" "$want" "$@"
}

test_family Input 1 base
test_family OrderedInput 1 base
test_family Input missing order
test_family OrderedInput 2 order
trial OrderedInput 3 both
trial Input missing both
for driver in Input OrderedInput; do
    best=1
    conflict=1
    if [[ $driver == OrderedInput ]]; then best=3; conflict=ambiguous; fi
    trial "$driver" "$best" base both
    trial "$driver" "$best" both base
    trial "$driver" "$conflict" base order
    trial "$driver" "$conflict" order base
    trial "$driver" "$best" base order both
    trial "$driver" "$best" both order base
done

# A larger requirement set can be incomparable. Establish the reverse
# ordering independently before asking for both directions together.
cat >> Compare.cod <<'COD'

export knowhow CrossComparable[ManifestSeal,ScannedSeal] {
    export func cross_cmp(expected:const ManifestSeal in M, scan:const ScannedSeal in S) -> Ordering
        where [const owner M, const owner S] {
        if (expected.serial < scan.serial) return LT;
        if (expected.serial > scan.serial) return GT;
        return EQ
    }
}
COD
sed 's/CrossComparable\[A,B\]/CrossComparable[B,A]/; s/return 2:/return 4:/' order > reverse
sed 's/CrossEq\[A,B\]/CrossComparable[B,A]/; s/return 3:/return 5:/' both > directions
test_family OrderedInput 4 reverse
trial OrderedInput 5 directions
trial OrderedInput ambiguous base directions
trial OrderedInput ambiguous directions base
