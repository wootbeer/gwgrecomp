#!/bin/sh
# apply-patches.sh <patch folder> <repo>
#
# Applies every lib-patches/<name>/*.patch to <repo> (a submodule), in order.
# The applied set is recorded in the repo's git folder; when lib-patches
# changes, the files the old and new sets touch are put back to the
# submodule's committed state (files the patches add are removed) and the new set is applied from scratch.
# (So don't keep your own edits in those files: they're reset then.)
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
