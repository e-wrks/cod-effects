#!/usr/bin/env bash
# Compare the two ways to enter the number rule in otherwise identical productions.
set -euo pipefail
repo=$(realpath "${1:?usage: factored.sh /path/to/built/cod-seed}")
here=$(dirname "$(realpath "$0")")
# The reader runs its current productions, including a separate copy with
# factored.diff. Each library has its own expected observations.
bash "$repo/workloads/level-3/transfer-manifest/authoring/check.sh" "$here"
