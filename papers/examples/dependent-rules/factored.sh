#!/usr/bin/env bash
# Compare the two ways to enter the number rule in otherwise identical productions.
set -euo pipefail
repo=$(realpath "${1:?usage: factored.sh /path/to/built/cod-seed}")
here=$(dirname "$(realpath "$0")")
stage=$(mktemp -d "${TMPDIR:-/tmp}/pcl-factored.XXXXXXXX")
trap 'rm -r -- "$stage"' EXIT
rev=5e29b626bb70b645aaeb71e03a935541b3ca8ca3
manifest=workloads/level-3/transfer-manifest
git -C "$repo" archive "$rev" booter "$manifest" | tar -xC "$stage"
ln -s "$repo/build" "$stage/build"
ln -s "$repo/.deps" "$stage/.deps"
cd "$stage/$manifest"
mkdir authoring/factored
cp authoring/entry/InlineFrame.cod authoring/factored/
patch -s --fuzz=0 -d authoring/factored -p1 < "$here/factored.diff"
patch -s --fuzz=0 -d authoring -p1 <<'PATCH'
--- a/check.sh
+++ b/check.sh
@@ -22 +22 @@
-for mode in candidate dependent entry baseline; do
+for mode in candidate dependent factored entry baseline; do
@@ -36,4 +36,7 @@
         cp "$here/.."/{InlineFrame,ManifestTokens}.cod "$src/"
     fi
+    if [[ $mode == factored ]]; then
+        cp "$here/../ManifestTokens.cod" "$here/factored/InlineFrame.cod" "$src/"
+    fi
     if [[ $mode == entry ]]; then
         cp "$here/../ManifestTokens.cod" "$here/entry"/{Number,InlineFrame,CheckEntry}.cod "$src/"
PATCH

# The comparison driver also needs older fixtures from the repository.
GIT_DIR=$(git -C "$repo" rev-parse --absolute-git-dir)
export GIT_DIR
bash authoring/check.sh "$here"
