#!/bin/sh
# apply-patches.sh <patch folder> <repo>
#
# Applies lib-patches/<name>/*.patch to a submodule, in order. When lib-patches
# has changed, the files the patches touch are put back first and all are applied
# again, so don't keep your own edits in those files.
set -e
patches=$1
repo=$2
record="$(git -C "$repo" rev-parse --absolute-git-dir)/gwgrecomp-patches"

if [ -d "$record" ] && diff -r "$record" "$patches" >/dev/null 2>&1; then
  echo "patches up to date: $patches"
  exit 0
fi

# Every file the recorded and the new patches touch.
files=$(cat "$record"/*.patch "$patches"/*.patch 2>/dev/null |
  sed -n 's|^+++ b/||p' | sort -u)
for f in $files; do
  if git -C "$repo" ls-files --error-unmatch "$f" >/dev/null 2>&1; then
    git -C "$repo" checkout -- "$f"
  else
    rm -f "$repo/$f"  # a file a patch adds
  fi
done

rm -rf "$record"
mkdir -p "$record"
for p in "$patches"/*.patch; do
  [ -f "$p" ] || continue
  git -C "$repo" apply "$(cd "$(dirname "$p")" && pwd)/$(basename "$p")"
  echo "applied: $p"
  cp "$p" "$record/"
done
