#!/usr/bin/env bash
# Use the normal checked booter and a disposable copy of the private pcl.
set -euo pipefail
repo=$(realpath "${1:?supply a built cod-seed checkout}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
client=$(realpath "${3:?supply the CoD example}")
stage=$(mktemp -d "${TMPDIR:-/tmp}/choice-example.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
export TMPDIR="$stage"
ulimit -s 65536
bash "$repo/workloads/level-3/parser-backtracking/stage.sh" "$stage" "$booter"
mkdir "$stage/providers"
cp "$client" "$stage/Example.cod"
cd "$stage"
bin/cod-booter --check-declarations Example.cod
bin/cod-booter --emit-c-provider Example.cod providers
test -s providers/cod_providers.c && test -s providers/cod_providers.h
bin/cod-booter --run Example.cod
