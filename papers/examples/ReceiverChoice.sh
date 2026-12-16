#!/usr/bin/env bash
# Test the two direct calls before comparing how a second call is selected.
set -euo pipefail
repo=$(realpath "${1:?supply the cod-seed repository}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
source_dir=$(dirname "$(realpath "$0")")
export PATH="$repo/.deps/llvm/bin:$PATH"
ulimit -s 65536
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
cd "$work"
cp "$source_dir/ReceiverChoice.cod" .
"$booter" --check-declarations ReceiverChoice.cod
"$booter" --run ReceiverChoice.cod > observed
expected_trace() {
    printf '%s\n' 10 10       # Direct predicate and stored rule both return false.
    printf '%s\n' 10 20 10 20 # Boolean choice on predicates and on accepted rules.
    printf '%s\n' 10 20 10    # The same two fields under Boolean and parser choice.
}
diff -u <(expected_trace) observed
cat observed

# Optional probe of the existing call operator profile, without proposed syntax.
# A successful binding tests invocation. Further composition is a separate question.
if [[ ${3:-} == --probe ]]; then
    for binding in 'action combined = pair' 'action combined:[-> bool] from (@print) in g = pair'; do
        sed -e '/^proc forward/i const proc Pair.(())() -> bool from (@print) { return parse(self) }' \
            -e "s/    assert !parse(pair)/    $binding;\n    assert !combined()/" \
            ReceiverChoice.cod > CallablePair.cod
        printf '%s\n' "$binding"
        if "$booter" --check-declarations CallablePair.cod > log 2>&1; then
            "$booter" --run CallablePair.cod > candidate
            diff -u observed candidate
            echo 'Same result and trace'
        else
            cat log
            grep -Fq 'operand checking failed (code 186)' log
            line=$(grep -n 'action combined' CallablePair.cod | cut -d: -f1)
            grep -Fq "CallablePair.cod:$line:5:" log
        fi
    done
fi
