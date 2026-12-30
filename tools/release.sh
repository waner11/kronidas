#!/bin/bash
# Makes the draft of a release for TAG from the packages in FOLDER. A person publishes it.
# Makes nothing if TAG is not the version of Kronidas, a package has no sum or a wrong one, or TAG has a release.
# usage: tools/release.sh TAG FOLDER (needs gh, with GH_REPO and a GH_TOKEN that can write)
set -euo pipefail
tag=$1
folder=$(realpath "$2")
cd "$(dirname "$0")/.."
fail() { echo "FAILED: $1"; exit 1; }

package=$(sed -n 's/^    version: "\(.*\)"$/\1/p' package.blood)
program=$(sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' src/main.blood)
[ "$tag" = "v$package" ] || fail "the tag is $tag and the version in package.blood is '$package'"
[ "$tag" = "v$program" ] || fail "the tag is $tag and VERSION in src/main.blood is '$program'"

(cd "$folder" && sha256sum -c --strict SHA256SUMS.txt) || fail "the packages do not match SHA256SUMS.txt"
# The check above says nothing of a package that is not in the file.
names=$(sed 's/^[^ ]* [ *]//' "$folder/SHA256SUMS.txt" | sort)
[ "$names" = $'kronidas-linux-x64.tar.gz\nkronidas-windows-x64.zip' ] ||
  fail "SHA256SUMS.txt does not have one sum for each package and nothing else"

# The list has the drafts too, but only for a token that can write.
releases=$(gh api --paginate "repos/$GH_REPO/releases" --jq '.[].tag_name') || fail "GitHub did not list the releases"
if grep -Fxq -- "$tag" <<< "$releases"; then fail "$tag already has a release"; fi

gh release create "$tag" --draft --verify-tag --title "Kronidas ${tag#v}" --notes-file tools/release.md \
  "$folder/kronidas-windows-x64.zip" "$folder/kronidas-linux-x64.tar.gz" "$folder/SHA256SUMS.txt" ||
  fail "the draft is missing or incomplete; delete it, if it is there, before you run this again"
