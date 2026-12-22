#!/usr/bin/env bash
# Run from any directory with a built cod-seed checkout as the first argument.
# Linux x86-64. Use the build in ../AuthoringComposableParsers.md#baseline-measurement.
# Both owner choices are already exercised by the original driver.
set -euo pipefail
repo=$(cd "${1:?give the path to a built cod-seed checkout}" && pwd)
base=e4e5134c5b13e5a0a2d4079be877919e70b5e7c3
work=workloads/level-3/fixity-expressions
clang="$repo/.deps/llvm/bin/clang"
temp_root=$(cd "${TMPDIR:-/tmp}" && pwd)
stage=$(mktemp -d "$temp_root/pcl-depth.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
git -C "$repo" archive "$base" booter/cod booter/native booter/shared booter/library/pcl "$work" |
    tar -x -C "$stage"
cd "$stage"
diff -qr booter/library/pcl "$repo/build/checked/lib/cod/pcl"
export TMPDIR=$stage
for part in path source source_use; do
    "$clang" -ffunction-sections -fdata-sections -Ibooter/shared -Ibooter/shared/include \
        -I"$repo/build/first" -c "booter/native/${part}_provider.c" -o "$part.o"
done

# Keep the first clean-input check. The stock observer expects a particular
# shallow tree. Retain the EOF, publication and diagnostic checks in parse_source.
sed -e 's/return accepted_result(result\.file, source, exercise)/return true/' \
    -e '/^behave /q' "$work/IndexedCosts.cod" > "$work/Depth.cod"
grep -q '^behave @print(check_index("precedence.cost":CString, Normal:Exercise))' "$work/Depth.cod"
"$repo/build/checked/bin/cod-booter" "$work/Depth.cod" depth.o
cat > observe.c <<'C'
#include <inttypes.h>
#include <stdio.h>

extern uint64_t __real_cod_lang_region_reserve(void *, uint64_t, uint64_t);
static uintptr_t low = UINTPTR_MAX, high;
static uint64_t samples, requested;

uint64_t __wrap_cod_lang_region_reserve(void *owner, uint64_t bytes, uint64_t align) {
    volatile unsigned char marker;
    uintptr_t address = (uintptr_t)&marker;
    if (address < low) low = address;
    if (address > high) high = address;
    ++samples;
    requested += bytes;
    return __real_cod_lang_region_reserve(owner, bytes, align);
}

__attribute__((destructor)) static void report(void) {
    if (samples) fprintf(stderr, "%" PRIuPTR ",%" PRIu64 ",%" PRIu64 "\n",
                         high - low, samples, requested);
}
C
"$clang" -O1 -Wl,--gc-sections -Wl,--wrap=cod_lang_region_reserve depth.o observe.c \
    -ffunction-sections -fdata-sections -Ibooter/shared -Ibooter/shared/include \
    "$repo/build/first/cod_providers.c" path.o source.o source_use.o \
    "$repo/build/lib/libcod-runtime.a" -o depth

echo 'shape,n,sampled_span_bytes,requests,requested_bytes'
for shape in calls groups arguments left right; do
    for n in 8 32 64; do
        python3 - "$shape" "$n" > precedence.cost <<'PY'
import sys
n = int(sys.argv[2])
expr = {"calls": "f(" * n + "x" + ")" * n, "groups": "(" * n + "x" + ")" * n,
        "arguments": "f(" + "x," * n + "x)", "left": "x+" * n + "x",
        "right": "x^" * n + "x"}[sys.argv[1]]
print("cost a = " + expr)
PY
        result=$(./depth 2> sample.csv)
        [[ $result == 1 && -s sample.csv ]] || { echo "Failed $shape $n ($result)" >&2; exit 1; }
        printf '%s,%s,%s\n' "$shape" "$n" "$(cat sample.csv)"
    done
done
