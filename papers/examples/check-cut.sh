#!/usr/bin/env bash
# Run against the same private compiler and library as the manifest reader.
set -euo pipefail
ulimit -s 65536
repo=$(realpath "${1:?pass a built cod-seed checkout}")
here=$(dirname "$(realpath "$0")")
TMPDIR=$(mktemp -d "${TMPDIR:-/tmp}/placement.XXXXXXXX")
export TMPDIR
trap 'rm -r -- "$TMPDIR"' EXIT
level=$repo/workloads/level-3
if [[ $# -gt 1 ]]; then
    driver=$(realpath "$2")
else
    cd "$repo"
    driver=$TMPDIR/driver
    mkdir "$driver"
    bash "$level/private-profile/prepare.sh" "$driver"
    bash "$level/private-profile/build.sh" "$driver"
fi
cd "$repo"
stage=$TMPDIR/read
mkdir -p "$stage/providers"
bash "$level/parser-authoring/stage.sh" "$driver" "$stage"
cp "$here/Cut.cod" "$stage/"
tool=$stage/bin/cod-booter
"$tool" --check-declarations "$stage/Cut.cod"
"$tool" --emit-c-provider "$stage/Cut.cod" "$stage/providers"
test -s "$stage/providers/cod_providers.c" && test -s "$stage/providers/cod_providers.h"
"$tool" --run "$stage/Cut.cod" > "$stage/events"
diff -u <(printf '%s\n' 9 2 38 1 2 2) "$stage/events"
paste -sd ' ' "$stage/events"
sha256sum --quiet -c "$driver/preserve"
