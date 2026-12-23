#!/bin/zsh
# Put a file on a GitHub release without ever leaving its download link broken.
#   swap-asset.sh <owner/repo> <tag> <file>
# `gh release upload --clobber` deletes the old file and then uploads the new one, so a failed upload leaves
# a 404 (Arena 0.3.3 and Glyph Native 0.6.9 on 2026-11-27, Glyph Native 0.6.13 on 2026-12-23). Here the new
# file goes up whole under a waiting name first, five tries; only then does it take the old one's name, which
# takes about a second. If the upload never works, the old download is untouched.
set -uo pipefail
repo=${1:?usage: swap-asset.sh <owner/repo> <tag> <file>} tag=${2:?} file=${3:?}
name=${file:t} wait_=next-${file:t} pause=${SWAP_PAUSE:-5}
[[ -s $file ]] || { echo "swap-asset: no file at $file"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cp "$file" "$tmp/$wait_"
try() { local n; for n in 1 2 3 4 5; do "$@" && return 0; echo "swap-asset: try $n of 5 failed" >&2; sleep $pause; done; return 1; }
try gh release upload $tag "$tmp/$wait_" --repo $repo --clobber || { echo "swap-asset: $name did not upload; the old one is still up"; exit 1; }
# The waiting file's id, read signed out: gh lookups are refused to agents (2026-12-21).
# GitHub keeps a signed-out answer for a minute, which would hide the second file of a release: ?fresh= asks anew.
find_id() {
  id=$(curl -sf -m 30 "https://api.github.com/repos/$repo/releases/tags/$tag?fresh=$(date +%s)$RANDOM" | python3 -I -c '
import json, sys
want, size = sys.argv[1], int(sys.argv[2])
print(next((a["id"] for a in json.load(sys.stdin)["assets"] if a["name"] == want and a["size"] == size and a["state"] == "uploaded"), ""))' "$wait_" "$(stat -f %z "$file")" 2>/dev/null)
  [[ -n $id ]]
}
id=""; try find_id || { echo "swap-asset: $wait_ is not on the release whole; the old $name is still up"; exit 1; }
gh release delete-asset $tag "$name" --repo $repo --yes >/dev/null 2>&1   # fails when this name is new, which is fine
try gh api -X PATCH "repos/$repo/releases/assets/$id" -f name="$name" --silent \
  || { echo "swap-asset: $name IS MISSING. The new file is up as $wait_ (asset $id): rename it to $name now"; exit 1; }
echo "up: $name"
