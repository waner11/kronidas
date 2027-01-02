#!/bin/bash
# Tries tools/release.sh without GitHub: each case has an origin that is a folder, a clone of it, packages with
# real sums and a made-up gh, all in a temporary folder.
# usage: tools/release_tests.sh [CASE...] (needs git)
set -euo pipefail
shopt -s inherit_errexit

root=$(cd "$(dirname "$0")/.." && pwd)
bot='github-actions[bot]'
bot_mail='41898282+github-actions[bot]@users.noreply.github.com'
before_sum=$(printf '%064d' 0)
notes='Packages for two systems.'

# What the cases use. Each one runs in a shell of its own.

fail() { told=yes; echo "FAILED $name: expected $1, got ${2//$'\n'/ | }"; exit 1; }
stopped() { [ "$told" ] || echo "FAILED $name: expected no error, got one from: $1"; }

# The files of the made-up repository.
package_file() { printf 'Package {\n    name: "kronidas"\n    version: "%s"\n    toolchain: "0.0.24"\n}\n' "$1"; }
main_file() { printf 'module kronidas.main\n\npub const VERSION: str = "%s"\n\npub fn main() {}\n' "$1"; }
bucket_file() {
  local version=$1 sum=$2 arm_sum=$3 address=${4:-https://github.com/$GH_REPO/releases/download/v$1/kronidas-windows-x64.zip}
  cat << EOF
{
    "version": "$version",
    "homepage": "https://github.com/$GH_REPO",
    "architecture": {
        "64bit": {
            "url": "$address",
            "extract_dir": "kronidas-windows-x64",
            "hash": "$sum"
        },
        "arm64": {
            "url": "https://github.com/$GH_REPO/releases/download/v$1/kronidas-windows-arm64.zip",
            "extract_dir": "kronidas-windows-arm64",
            "hash": "$arm_sum"
        }
    },
    "bin": "kronidas.exe",
    "autoupdate": {
        "architecture": {
            "64bit": {
                "url": "https://github.com/$GH_REPO/releases/download/v\$version/kronidas-windows-x64.zip"
            },
            "arm64": {
                "url": "https://github.com/$GH_REPO/releases/download/v\$version/kronidas-windows-arm64.zip"
            }
        },
        "hash": {
            "url": "\$baseurl/SHA256SUMS.txt"
        }
    }
}
EOF
}

# Prints the tree of a commit of origin with the new text of some files: tree_of COMMIT [FILE TEXT]...
tree_of() {
  local GIT_INDEX_FILE blob
  export GIT_INDEX_FILE=$home/index
  git -C "$origin" read-tree "$1"
  shift
  while [ $# -gt 0 ]; do
    blob=$(printf '%s\n' "$2" | git -C "$origin" hash-object -w --stdin)
    git -C "$origin" update-index --add --cacheinfo "100644,$blob,$1"
    shift 2
  done
  git -C "$origin" write-tree
}

# Makes a commit after the main of origin and prints it, without moving main: made MESSAGE [FILE TEXT]...
made() {
  local message=$1 tree
  shift
  tree=$(tree_of main "$@")
  git -C "$origin" -c user.name=Somebody -c user.email=somebody@example.com commit-tree -p main -m "$message" "$tree"
}
set_ref() { git -C "$origin" update-ref "$1" "$2"; }
add() {
  local commit
  commit=$(made "$@")
  set_ref refs/heads/main "$commit"
}

# The commit that a version has to have after PARENT, made here without the script.
version_commit() {
  local version=$1 parent=$2 tree date
  tree=$(tree_of "$parent" package.blood "$(package_file "$version")" src/main.blood "$(main_file "$version")")
  date=$(git -C "$origin" show -s --format=%cI "$parent")
  GIT_AUTHOR_NAME=$bot GIT_AUTHOR_EMAIL=$bot_mail GIT_AUTHOR_DATE=$date \
    GIT_COMMITTER_NAME=$bot GIT_COMMITTER_EMAIL=$bot_mail GIT_COMMITTER_DATE=$date \
    git -C "$origin" commit-tree -p "$parent" -m "Kronidas $version" "$tree"
}

place() { home=$1 origin=$1/origin.git clone=$1/clone packages=$1/packages; export GH_STATE=$1/state; }

# Stops everything unless a call of gh or a push from the clone stays in the temporary folder.
guard() {
  local address
  [ "$(command -v gh)" = "$bin/gh" ] || { echo "FAILED: gh is not the made-up one"; exit 1; }
  while read -r address; do
    [[ $address == "$work"/* ]] || { echo "FAILED: origin is $address, out of the temporary folder"; exit 1; }
  done <<< "$(git -C "$clone" remote get-url --all origin; git -C "$clone" remote get-url --push --all origin)"
}

# Takes a new clone, as each job does, at the main of now: take [OPTION...]
take() {
  rm -rf "$clone"
  git clone -q --no-local "$@" "$origin" "$clone"
  guard
  GITHUB_SHA=$(git -C "$clone" rev-parse HEAD)
}

hook() { mkdir -p "$1/hooks"; printf '#!/bin/sh\n%s\n' "$2" > "$1/hooks/$3"; chmod +x "$1/hooks/$3"; }
before_push() { hook "$clone/.git" "$1" pre-push; }
# Sends what git is about to push, so that it arrives, and then does the rest.
arrives_then() {
  before_push "while read -r _ sha ref _; do git push -q --no-verify '$origin' \"\$sha:\$ref\" || exit 2; done
$1"
}

refs() { git -C "$origin" for-each-ref --format='%(refname) %(objectname)'; }
at() { git -C "$origin" rev-parse -q --verify "$1" || echo none; }

# The version is on main with its tag, as after the push of an order.
tagged() { set_ref refs/heads/main "$built"; set_ref refs/tags/v0.2.0 "$built"; }
released() {
  echo "v0.2.0 false 20 $bot" >> "$GH_STATE/releases"
  mkdir -p "$GH_STATE/assets/v0.2.0"
  cp "$packages"/* "$GH_STATE/assets/v0.2.0"
}
windows_sum() { sed -n 's/ .*windows-x64\.zip$//p' "$1/SHA256SUMS.txt"; }
arm_sum() { sed -n 's/ .*windows-arm64\.zip$//p' "$1/SHA256SUMS.txt"; }

run() {
  refs_before=$(refs)
  releases_before=$(cat "$GH_STATE/releases")
  : > "$GH_STATE/calls"
  : > "$GITHUB_OUTPUT"
  : > "$GITHUB_STEP_SUMMARY"
  code=0
  out=$(cd "$clone" && bash tools/release.sh "$@" 2>&1) || code=$?
}

says() { local text; for text; do [[ $out == *"$text"* ]] || fail "'$text'" "$out"; done; }
silent() { local text; for text; do [[ $out != *"$text"* ]] || fail "no '$text'" "$out"; done; }
same() { [ "$2" = "$3" ] || fail "$1 to be $2" "$3"; }
called() {
  local wanted=''
  [ $# = 0 ] || wanted=$(printf '%s\n' "$@")
  same "the calls of gh" "$wanted" "$(cut -d ' ' -f 1,2 "$GH_STATE/calls")"
}
refs_kept() { same "origin" "$refs_before" "$(refs)"; }
releases_kept() { same "the releases" "$releases_before" "$(cat "$GH_STATE/releases")"; }
no_release() {
  ! grep -E '^(release create|api --method)' "$GH_STATE/calls" || fail "no call of gh that writes" "$(cat "$GH_STATE/calls")"
  releases_kept
}
untouched() { refs_kept; no_release; }
ended() { [ "$code" = 0 ] || fail "code 0" "code $code: $out"; says "$@"; silent 'FAILED:'; }
# The last run ended with 1 and a line with the reason, which has each of those texts.
stops() {
  local text reason
  [ "$code" = 1 ] || fail "code 1" "code $code: $out"
  reason=$(grep '^FAILED: ' <<< "$out") || fail "a line with the reason" "$out"
  for text; do [[ $reason == *"$text"* ]] || fail "the reason '$text'" "$out"; done
  [ ! -s "$GITHUB_OUTPUT" ] || fail "no output" "$(cat "$GITHUB_OUTPUT")"
}
refused() { stops "$@"; untouched; }

finish_order='gh workflow run release.yml -f version=0.2.0 -f finish=true'
nowhere() { git -C "$clone" remote set-url origin "$work/nowhere.git"; }

# An order, before the builds.

goes_on() {
  ended
  untouched
  same "the output" "version=$1"$'\n'"commit=$2" "$(cat "$GITHUB_OUTPUT")"
}
case_check_good() {
  REAL=true run check 0.2.0
  goes_on 0.2.0 "$built"
  called 'api --paginate'
}
case_check_form() {
  local version
  for version in v0.2.0 0.2 0.2.0.1 01.2.0 0.2.0-rc1 '' ' 0.2.0' '0.2.0;ls' $'0.2.0\n0.3.0'; do
    run check "$version"
    refused 'is not a version such as 1.2.3'
    called
  done
  run commit v0.2.0 "$built"
  refused 'is not a version such as 1.2.3'
  PUBLISH=true run publish v0.2.0 "$built" "$packages"
  refused 'is not a version such as 1.2.3'
  PUBLISH=true run scoop v0.2.0
  refused 'is not a version such as 1.2.3'
  run report v0.2.0
  refused 'is not a version such as 1.2.3'
}
case_check_old() {
  run check 0.0.9
  refused '0.0.9 is not greater than 0.1.0'
}
case_check_ten() {
  local commit
  set_ref refs/tags/v0.9.0 "$start"
  commit=$(version_commit 0.10.0 "$start")
  REAL=true run check 0.10.0
  goes_on 0.10.0 "$commit"
  set_ref refs/tags/v0.10.0 "$start"
  run check 0.9.1
  refused '0.9.1 is not greater than 0.10.0'
}
case_check_tag() {
  tagged
  take
  REAL=true run check 0.2.0
  refused 'v0.2.0 is already there' "$finish_order"
  released
  REAL=true run check 0.2.0
  refused 'v0.2.0 is already there' "$finish_order"
}
case_check_release() {
  echo 'v0.2.0 false 20 somebody' >> "$GH_STATE/releases"
  REAL=true run check 0.2.0
  refused '0.2.0 already has a release'
}
case_check_nolist() {
  echo 'api releases' > "$GH_STATE/fail"
  REAL=true run check 0.2.0
  refused 'GitHub did not list the releases'
  PUBLISH=true run publish 0.2.0 "$built" "$packages"
  refused 'GitHub did not list the releases'
  PUBLISH=true run scoop 0.2.0
  refused 'GitHub did not list the releases'
}
case_check_branch() {
  export GITHUB_REF=refs/heads/other
  REAL=true run check 0.2.0
  refused 'only from main' refs/heads/other
  REAL=true FINISH=true run check 0.2.0
  refused 'only from main' refs/heads/other
  tagged
  take
  REAL=true FINISH=true run check 0.2.0
  refused 'only from main' refs/heads/other
}
case_check_owner() {
  export GITHUB_TRIGGERING_ACTOR=another
  REAL=true run check 0.2.0
  refused 'only the owner' another
  run check 0.2.0
  goes_on 0.2.0 "$built"
  tagged
  take
  REAL=true FINISH=true run check 0.2.0
  refused 'only the owner' another
}
case_check_moved() {
  add 'Another change'
  REAL=true run check 0.2.0
  refused 'main moved' 'start it again'
}
case_check_try() {
  add 'Another change'
  GITHUB_REF=refs/heads/other run check 0.2.0
  goes_on 0.2.0 "$built"
  GITHUB_REF=refs/pull/7/merge REAL=false FINISH='' run check 0.2.0
  goes_on 0.2.0 "$built"
}
case_check_noorigin() {
  nowhere
  REAL=true run check 0.2.0
  refused 'origin did not answer'
  REAL=true FINISH=true run check 0.2.0
  refused 'origin did not answer'
  run next
  refused 'origin did not answer'
  run commit 0.2.0 "$built"
  refused 'origin did not answer'
  PUBLISH=true run publish 0.2.0 "$built" "$packages"
  refused 'origin did not answer'
  released
  PUBLISH=true run scoop 0.2.0
  refused 'origin did not answer'
}
case_next() {
  local tag
  for tag in v0.9.0 v0.10.3 v1.2 v01.5.0 v9.9.9-rc1 nightly 7.0.0 old/refs/tags/v8.0.0; do set_ref "refs/tags/$tag" "$start"; done
  run next
  ended
  untouched
  same "the next version" 0.10.4 "$out"
}
case_next_notag() {
  local version
  set_ref refs/tags/nightly "$start"
  git -C "$origin" update-ref -d refs/tags/v0.1.0
  run next
  refused 'no tag such as v1.2.3'
  code=0
  version=$(cd "$clone" && bash tools/release.sh next 2> "$home/errors") || code=$?
  out=$(cat "$home/errors")
  same "the version" '' "$version"
  refused 'no tag such as v1.2.3'
  run check 0.2.0
  refused 'no tag such as v1.2.3'
}

# An order that ends an older one.

finish() { REAL=true FINISH=true run check 0.2.0; }
case_finish_good() {
  tagged
  add 'Another change'
  take
  finish
  goes_on 0.2.0 "$built"
  add 'A change after the order'
  finish
  goes_on 0.2.0 "$built"
  GITHUB_REF=refs/heads/other FINISH=true run check 0.2.0
  goes_on 0.2.0 "$built"
  released
  finish
  goes_on 0.2.0 "$built"
}
case_finish_notag() {
  finish
  refused 'nothing to finish'
}
case_finish_hand() {
  local half
  set_ref refs/tags/v0.2.0 "$built"
  take
  finish
  refused 'v0.2.0 is not of this workflow'

  set_ref refs/tags/v0.2.0 "$start"
  finish
  refused 'v0.2.0 is not of this workflow'

  for half in "$(made Half package.blood "$(package_file 0.2.0)")" "$(made Half src/main.blood "$(main_file 0.2.0)")"; do
    set_ref refs/heads/main "$half"
    set_ref refs/tags/v0.2.0 "$half"
    take
    finish
    refused 'v0.2.0 is not of this workflow'
  done

  tagged
  git -C "$origin" -c user.name=Somebody -c user.email=somebody@example.com tag -f -a -m 'By hand' v0.2.0 "$built" > /dev/null
  take
  finish
  refused 'v0.2.0 is not of this workflow'
}
case_finish_newer() {
  tagged
  add 'Another change'
  set_ref refs/tags/v0.10.0 main
  take
  finish
  refused 'a newer version' 0.10.0
}

# The commit of a version.

at_version() {
  ended
  untouched
  called
  same "the commit" "$1" "$(git -C "$clone" rev-parse HEAD)"
  same "the changes of the folder" '' "$(git -C "$clone" status --porcelain)"
}
case_commit_same() {
  take --depth 1
  run commit 0.2.0 "$built"
  at_version "$built"
  same "the files of the commit" $'package.blood\nsrc/main.blood' "$(git -C "$clone" diff --name-only HEAD^ HEAD)"
  same "package.blood" "$(package_file 0.2.0)" "$(cat "$clone/package.blood")"
  same "src/main.blood" "$(main_file 0.2.0)" "$(cat "$clone/src/main.blood")"

  take --depth 1 -c core.autocrlf=true
  git -C "$clone" config user.name Another
  git -C "$clone" config user.email another@example.com
  git -C "$clone" config commit.gpgsign true
  TZ=Asia/Tokyo run commit 0.2.0 "$built"
  at_version "$built"
}
case_commit_other() {
  run commit 0.2.0 "$start"
  refused "not $start"
}
case_commit_noline() {
  add 'No number' package.blood 'Package {}'
  take
  run commit 0.2.0 "$built"
  refused 'package.blood does not have'
  add 'Two numbers' package.blood "$(package_file 0.1.0; package_file 0.1.0)"
  take
  run commit 0.2.0 "$built"
  refused 'package.blood does not have'
  add 'No constant' package.blood "$(package_file 0.1.0)" src/main.blood 'pub fn main() {}'
  take
  run commit 0.2.0 "$built"
  refused 'src/main.blood does not have'
}
case_commit_tagged() {
  tagged
  # The checkout of the tag then puts a shorter file in the place of the one that bash is reading.
  add 'Another script' tools/release.sh "$(sed '1a # A line that the script of the tag does not have.' "$root/tools/release.sh")"
  take --depth 1
  run commit 0.2.0 "$built"
  at_version "$built"
}
case_commit_tree() {
  local commit
  add 'The real files' package.blood "$(cat "$root/package.blood")" src/main.blood "$(cat "$root/src/main.blood")"
  take
  run check 99.0.0
  ended
  commit=$(sed -n 's/^commit=//p' "$GITHUB_OUTPUT")
  take --depth 1
  run commit 99.0.0 "$commit"
  at_version "$commit"
  same "the changes" $'1\t1\tpackage.blood\n1\t1\tsrc/main.blood' "$(git -C "$clone" diff --numstat HEAD^ HEAD)"
  grep -Fxq '    version: "99.0.0"' "$clone/package.blood" || fail "99.0.0 in package.blood" "another"
  grep -Fxq 'pub const VERSION: str = "99.0.0"' "$clone/src/main.blood" || fail "99.0.0 in src/main.blood" "another"
}
case_commit_already() {
  local commit
  add 'By hand' package.blood "$(package_file 0.2.0)" src/main.blood "$(main_file 0.2.0)"
  take
  commit=$(version_commit 0.2.0 "$GITHUB_SHA")
  run commit 0.2.0 "$commit"
  at_version "$commit"
  same "the parent" "$GITHUB_SHA" "$(git -C "$clone" rev-parse HEAD^)"
}

program() {
  printf '%s\n' '#!/bin/sh' "[ \"\$1\" = --version ] || exit 9" "$1" > "$home/program"
  chmod +x "$home/program"
}
case_says_good() {
  nowhere
  program 'echo kronidas 0.1.0'
  (
    unset GITHUB_SHA GITHUB_REF GH_REPO
    run says "$home/program"
    ended
  )
}
case_says_other() {
  program 'echo kronidas 0.1.1'
  run says "$home/program"
  refused 'kronidas 0.1.1' 'kronidas 0.1.0'
  program 'echo kronidas 0.1.0; exit 3'
  run says "$home/program"
  refused 'did not say its version'
  run says "$home/nothing"
  refused 'did not say its version'
}

# The release.

publish() { PUBLISH=true run publish 0.2.0 "$built" "$packages"; }
text() { printf '%s\n' "### Changes since $1" "${@:2}" '' "$notes"; }
usual_text() { text 0.1.0 '- Second (#2)' '- Third (#4)'; }
is_out() {
  local file
  ended
  grep -q '^v0.2.0 false ' "$GH_STATE/releases" || fail "a release" "$(cat "$GH_STATE/releases")"
  same "the files" $'SHA256SUMS.txt\nkronidas-linux-x64.tar.gz\nkronidas-windows-arm64.zip\nkronidas-windows-x64.zip' "$(cd "$GH_STATE/assets/v0.2.0" && printf '%s\n' * | LC_ALL=C sort)"
  for file in "$packages"/*; do cmp "$file" "$GH_STATE/assets/v0.2.0/${file##*/}" || fail "the file $file" "another"; done
}
case_publish_good() {
  local create
  publish
  is_out
  same "origin" "refs/heads/main $built"$'\n'"refs/tags/v0.1.0 $first"$'\n'"refs/tags/v0.2.0 $built" "$(refs)"
  called 'api --paginate' 'api --paginate' 'release create'
  same "the text" "$(usual_text)" "$(cat "$GH_STATE/notes/v0.2.0")"
  create=$(tail -n 1 "$GH_STATE/calls")
  [[ $create == *' --latest '* ]] || fail "--latest" "$create"
  [[ $create == *' --verify-tag '* ]] || fail "--verify-tag" "$create"
  [[ $create == *' --title Kronidas 0.2.0 '* ]] || fail "the title Kronidas 0.2.0" "$create"
}
only_told() {
  ended "$(usual_text)" 'release create v0.2.0'
  untouched
  same "the summary" "$(usual_text)" "$(cat "$GITHUB_STEP_SUMMARY")"
}
case_publish_try() {
  add 'Another change'
  run publish 0.2.0 "$built" "$packages"
  only_told
  says "push --atomic origin $built:refs/heads/main $built:refs/tags/v0.2.0"
  PUBLISH=false run publish 0.2.0 "$built" "$packages"
  only_told
  (
    unset GITHUB_STEP_SUMMARY
    cd "$clone"
    bash tools/release.sh publish 0.2.0 "$built" "$packages" > /dev/null
  )

  tagged
  take
  echo "v0.2.0 true 30 $bot" >> "$GH_STATE/releases"
  run publish 0.2.0 "$built" "$packages"
  only_told
  says 'DELETE'
  silent 'push --atomic'
}
case_publish_changed() {
  echo more >> "$packages/kronidas-windows-x64.zip"
  publish
  refused 'do not match'
  called
}
case_publish_nosum() {
  sed -i '/linux/d' "$packages/SHA256SUMS.txt"
  publish
  refused 'one sum for each package'
  called
}
case_publish_extra() {
  echo more > "$packages/more.txt"
  (cd "$packages" && sha256sum more.txt >> SHA256SUMS.txt)
  publish
  refused 'one sum for each package'
  called
}
case_publish_absent() {
  rm "$packages/kronidas-linux-x64.tar.gz"
  publish
  refused 'do not match'
  rm "$packages/SHA256SUMS.txt"
  publish
  refused 'do not match'
  called
}
case_publish_other() {
  set_ref refs/tags/v0.2.0 "$start"
  publish
  refused 'v0.2.0 is the commit' "$start"
  released
  publish
  refused 'v0.2.0 is the commit' "$start"
}
case_publish_release() {
  echo 'v0.2.0 false 20 somebody' >> "$GH_STATE/releases"
  publish
  refused 'already has a release'
}
case_publish_draft() {
  echo 'v0.2.0 true 20 somebody' >> "$GH_STATE/releases"
  publish
  refused 'already has a release'
  sed -i "s/20 somebody/20 $bot/" "$GH_STATE/releases"
  publish
  refused 'already has a release'
  run publish 0.2.0 "$built" "$packages"
  refused 'already has a release'
}
case_publish_newer() {
  set_ref refs/tags/v0.10.0 "$start"
  publish
  refused 'a newer version' 0.10.0
}
case_publish_moved() {
  add 'Another change'
  before_push "echo pushed > '$home/pushed'"
  publish
  refused 'main moved' 'start it again'
  PUBLISH=true run publish 0.2.0 "$start" "$packages"
  refused 'main moved' 'start it again'
  [ ! -e "$home/pushed" ] || fail "no push" "one"
}
case_publish_raced() {
  local other
  other=$(made 'Another change')
  before_push "git --git-dir='$origin' update-ref refs/heads/main $other"
  publish
  stops 'nothing was published' 'main moved' 'start it again'
  silent 'the push was refused'
  no_release
  same "main" "$other" "$(at refs/heads/main)"
  same "the tag" none "$(at refs/tags/v0.2.0)"
}
case_publish_refused() {
  hook "$origin" "[ \"\$1\" != refs/heads/main ]" update
  publish
  refused 'nothing was published' 'the push was refused'
  silent 'main moved'
}
case_publish_unread() {
  # Without that file the folder is not a repository.
  arrives_then "mv '$origin/HEAD' '$home/HEAD'; exit 1"
  publish
  mv "$home/HEAD" "$origin/HEAD"
  stops 'may have arrived' "$finish_order"
  silent 'nothing was published'
  no_release
  same "the tag" "$built" "$(at refs/tags/v0.2.0)"
}
case_publish_lost() {
  local other
  arrives_then 'exit 1'
  publish
  is_out
  same "main" "$built" "$(at refs/heads/main)"
  same "the tag" "$built" "$(at refs/tags/v0.2.0)"

  # Another change can also come to main right after the push.
  other=$(made 'Another change')
  set_ref refs/heads/main "$start"
  git -C "$origin" update-ref -d refs/tags/v0.2.0
  sed -i '/^v0.2.0 /d' "$GH_STATE/releases"
  arrives_then "git --git-dir='$origin' update-ref refs/heads/main $other; exit 1"
  publish
  is_out
  same "main" "$other" "$(at refs/heads/main)"
  same "the tag" "$built" "$(at refs/tags/v0.2.0)"
}
case_publish_commit() {
  PUBLISH=true run publish 0.2.0 "$start" "$packages"
  refused "not $start"
  run publish 0.2.0 "$start" "$packages"
  refused "not $start"
}

case_release_lost() {
  echo 'release answer' > "$GH_STATE/fail"
  publish
  is_out
  called 'api --paginate' 'api --paginate' 'release create' 'api --paginate'
}
case_release_unread() {
  echo 'release answer and api releases' > "$GH_STATE/fail"
  publish
  stops 'may be out' "$finish_order"
  silent 'the release was not made'
  same "the tag" "$built" "$(at refs/tags/v0.2.0)"
}

# The release of a tag that is already there.

again() {
  tagged
  add 'Another change'
  take
  before_push 'echo "no push was wanted"; exit 1'
}
case_again_create() {
  again
  add 'A change after the order'
  publish
  is_out
  refs_kept
  silent 'no push was wanted'
  same "the text" "$(usual_text)" "$(cat "$GH_STATE/notes/v0.2.0")"

  again
  sed -i '/^v0.2.0 /d' "$GH_STATE/releases"
  echo 'release create' > "$GH_STATE/fail"
  publish
  stops 'the release was not made' "$finish_order"
  refs_kept
  releases_kept
}
case_again_out() {
  again
  released
  publish
  ended '0.2.0 is already published'
  untouched
  set_ref refs/tags/v0.10.0 "$start"
  run publish 0.2.0 "$built" "$packages"
  ended '0.2.0 is already published'
  untouched
}
case_again_own_draft() {
  again
  printf '%s\n' "v0.2.0 true 30 $bot" "v0.3.0 true 31 $bot" "v0.2.0 true 32 $bot" >> "$GH_STATE/releases"
  echo 'api delete' > "$GH_STATE/fail"
  publish
  stops 'the draft 30' "$finish_order"
  refs_kept
  releases_kept
  called 'api --paginate' 'api --paginate' 'api --method'
  rm "$GH_STATE/fail"
  publish
  is_out
  refs_kept
  called 'api --paginate' 'api --paginate' 'api --method' 'api --method' 'release create'
  same "the drafts" "v0.3.0 true 31 $bot" "$(grep ' true ' "$GH_STATE/releases")"
}
case_again_person_draft() {
  again
  printf '%s\n' "v0.2.0 true 30 $bot" 'v0.2.0 true 31 somebody' "v0.2.0 true 32 $bot" >> "$GH_STATE/releases"
  publish
  refused 'the draft 31 of somebody'
  run publish 0.2.0 "$built" "$packages"
  refused 'the draft 31 of somebody'
}
case_again_newer() {
  again
  set_ref refs/tags/v0.10.0 main
  publish
  refused 'a newer version' 0.10.0
}

# The text of the release.

case_text_order() {
  echo 'api pulls' > "$GH_STATE/fail"
  publish
  refused 'did not list the pull requests'
  rm "$GH_STATE/fail"

  echo 'v0.0.5 false 2 somebody' >> "$GH_STATE/releases"
  publish
  is_out
  same "the text" "$(usual_text)" "$(cat "$GH_STATE/notes/v0.2.0")"

  again
  sed -i '/^v0.2.0 /d' "$GH_STATE/releases"
  echo 'api pulls' > "$GH_STATE/fail"
  publish
  refused 'did not list the pull requests'
}
case_text_signs() {
  local title
  # shellcheck disable=SC2016 # nothing here has to run
  title='$(touch x) `touch x` & \ \1 \n / '\'' " %s ${HOME} * <b> (#4)'
  printf '%s\n' "$third $title" "$second -n (#2)" > "$GH_STATE/prs"
  publish
  is_out
  same "the text" "$(text 0.1.0 '- -n (#2)' "- $title")" "$(cat "$GH_STATE/notes/v0.2.0")"
  [ ! -e "$clone/x" ] || fail "no command run" "the file x"
}
case_text_none() {
  echo "$first First (#1)" > "$GH_STATE/prs"
  publish
  is_out
  same "the text" "$(text 0.1.0 '- No pull request was merged since then.')" "$(cat "$GH_STATE/notes/v0.2.0")"
  : > "$GH_STATE/prs"
  take
  GITHUB_SHA=$start
  tagged
  run publish 0.2.0 "$built" "$packages"
  ended 'already published'
}
case_text_unpublished() {
  set_ref refs/tags/v0.1.5 "$second"
  echo "v0.1.5 true 5 somebody" >> "$GH_STATE/releases"
  take
  publish
  is_out
  same "the text" "$(usual_text)" "$(cat "$GH_STATE/notes/v0.2.0")"
}
case_text_finish() {
  again
  echo "$(at refs/heads/main) Later (#9)" >> "$GH_STATE/prs"
  publish
  is_out
  same "the text" "$(usual_text)" "$(cat "$GH_STATE/notes/v0.2.0")"
}

# Scoop.

scoop() { PUBLISH=true run scoop 0.2.0; }
bucket() { git -C "$origin" show main:bucket/kronidas.json; }
# Scoop has one new commit after PARENT, with the version, the address and the sum of the release.
offered() {
  ended
  no_release
  same "the parent" "$1" "$(at main^)"
  same "the files of the commit" bucket/kronidas.json "$(git -C "$origin" diff --name-only main^ main)"
  same "bucket/kronidas.json" "$(bucket_file 0.2.0 "$(windows_sum "$GH_STATE/assets/v0.2.0")" "$(arm_sum "$GH_STATE/assets/v0.2.0")")" "$(bucket)"
  same "the message" 'Offer Kronidas 0.2.0 through Scoop' "$(git -C "$origin" show -s --format=%B main)"
  same "the author" "$bot <$bot_mail> $bot <$bot_mail>" "$(git -C "$origin" show -s --format='%an <%ae> %cn <%ce>' main)"
  same "the tag" "$built" "$(at refs/tags/v0.2.0)"
}
case_scoop_good() {
  tagged
  released
  take --depth 1
  scoop
  offered "$built"
  called 'api --paginate' 'release download'
  scoop
  ended 'already offers 0.2.0'
  untouched
}
case_scoop_moved() {
  local other
  tagged
  released
  take --depth 1
  add 'Another change' other.txt other
  other=$(at main)
  scoop
  offered "$other"

  tagged
  take --depth 1
  other=$(made 'Another change' other.txt other)
  before_push "[ -e '$home/moved' ] || git --git-dir='$origin' update-ref refs/heads/main $other; touch '$home/moved'"
  scoop
  offered "$other"
}
case_scoop_refused() {
  tagged
  released
  take
  hook "$origin" "echo push >> '$home/pushes'; exit 1" update
  scoop
  refused 'five times' "$finish_order"
  same "the pushes" 5 "$(grep -c push "$home/pushes")"
  add 'Another sum' bucket/kronidas.json "$(bucket_file 0.2.0 "$before_sum" "$before_sum")"
  rm "$home/pushes"
  scoop
  refused 'five times' "$finish_order"
  same "the pushes" 5 "$(grep -c push "$home/pushes")"
}
case_scoop_same() {
  tagged
  released
  add 'Already there' bucket/kronidas.json "$(bucket_file 0.2.0 "$(windows_sum "$packages")" "$(arm_sum "$packages")")"
  scoop
  ended 'already offers 0.2.0'
  untouched
}
case_scoop_newer() {
  tagged
  released
  add 'A newer one' bucket/kronidas.json "$(bucket_file 0.10.0 "$before_sum" "$before_sum")"
  scoop
  ended 'already offers 0.10.0'
  untouched
}
case_scoop_unpublished() {
  tagged
  scoop
  refused '0.2.0 is not published'
  echo "v0.2.0 true 20 $bot" >> "$GH_STATE/releases"
  scoop
  refused '0.2.0 is not published'
}
other_packages() {
  cp -r "$packages" "$home/other"
  echo more >> "$home/other/kronidas-windows-x64.zip"
  (cd "$home/other" && sha256sum kronidas-* > SHA256SUMS.txt)
}
case_scoop_sum() {
  tagged
  released
  other_packages
  PUBLISH=true run scoop 0.2.0 "$home/other"
  offered "$built"

  tagged
  echo 'release download' > "$GH_STATE/fail"
  scoop
  refused 'did not give SHA256SUMS.txt'
  rm "$GH_STATE/fail"
  sed -i '/windows/d' "$GH_STATE/assets/v0.2.0/SHA256SUMS.txt"
  scoop
  refused 'one sum of kronidas-windows-x64.zip'
  cp "$packages/SHA256SUMS.txt" "$GH_STATE/assets/v0.2.0/SHA256SUMS.txt"
  sed -i '/arm64/d' "$GH_STATE/assets/v0.2.0/SHA256SUMS.txt"
  scoop
  refused 'one sum of kronidas-windows-arm64.zip'
}
case_scoop_mend() {
  local other
  tagged
  released
  add 'Another sum' bucket/kronidas.json "$(bucket_file 0.2.0 "$before_sum" "$before_sum")"
  other=$(at main)
  scoop
  offered "$other"
  tagged
  add 'Another address' bucket/kronidas.json \
    "$(bucket_file 0.2.0 "$(windows_sum "$packages")" "$(arm_sum "$packages")" https://github.com/another/kronidas/releases/download/v0.1.0/kronidas-windows-x64.zip)"
  other=$(at main)
  scoop
  offered "$other"
  tagged
  add 'No sum' bucket/kronidas.json "$(bucket_file 0.1.0 "$before_sum" "$before_sum" | sed '/"hash"/d')"
  scoop
  refused 'bucket/kronidas.json does not have'
}
case_scoop_try() {
  local sum changes
  other_packages
  sum=$(windows_sum "$home/other")
  arm=$(arm_sum "$home/other")
  run scoop 0.2.0 "$home/other"
  ended
  untouched
  called
  changes=$({ diff <(bucket_file 0.1.0 "$before_sum" "$before_sum") <(bucket_file 0.2.0 "$sum" "$arm") || true; } | sed -n 's/^> /+/p; s/^< /-/p' | sort)
  same "the change" "$changes" "$(grep '^[-+] ' <<< "$out" | sort)"
  same "the change in the summary" "$changes" "$(grep '^[-+] ' "$GITHUB_STEP_SUMMARY" | sort)"
  same "the changes of the folder" '' "$(git -C "$clone" status --porcelain)"
  PUBLISH=false run scoop 0.2.0
  refused 'FOLDER is missing'
}

# What is done and what is left.

reports() {
  ended "$@"
  untouched
  same "the summary" "$out" "$(cat "$GITHUB_STEP_SUMMARY")"
}
case_report_nothing() {
  run report 0.2.0
  reports 'nothing was published' 'main, the tags and the releases are as they were'
  silent 'Left:' "$finish_order"
  called 'api --paginate'
  released
  run report 0.2.0
  reports 'nothing was published'
  silent 'Left:' "$finish_order"
}
case_report_tag() {
  tagged
  run report 0.2.0
  reports 'Done: main and the tag v0.2.0' 'Left: the release and Scoop' "$finish_order"
  echo "v0.2.0 true 20 $bot" >> "$GH_STATE/releases"
  run report 0.2.0
  reports 'Done: main and the tag v0.2.0' 'Left: the release and Scoop' "$finish_order"
}
case_report_release() {
  tagged
  released
  run report 0.2.0
  reports 'Done: main, the tag v0.2.0 and the release' 'Left: Scoop' "$finish_order"
}
case_report_all() {
  tagged
  released
  take --depth 1
  git -C "$clone" fetch -q --depth 1 "$origin" "$start"
  git -C "$clone" checkout -q --detach "$start"
  add 'Scoop' bucket/kronidas.json "$(bucket_file 0.2.0 "$(windows_sum "$packages")" "$(arm_sum "$packages")")"
  run report 0.2.0
  reports 'Done: all'
  silent 'Left:' "$finish_order"
  add 'A newer one' bucket/kronidas.json "$(bucket_file 0.10.0 "$before_sum" "$before_sum")"
  run report 0.2.0
  reports 'Done: all'
  silent 'Left:' "$finish_order"
}
case_report_wrong_scoop() {
  local sum file
  tagged
  released
  sum=$(windows_sum "$packages")
  arm=$(arm_sum "$packages")
  for file in "$(bucket_file 0.2.0 "$before_sum" "$before_sum")" "$(bucket_file 0.2.0 "$sum" "$arm" https://example.com/kronidas-windows-x64.zip)" \
    "$(bucket_file 0.2.0 "$sum" "$arm" | sed '/"hash"/d')"; do
    add 'Wrong' bucket/kronidas.json "$file"
    run report 0.2.0
    reports 'Done: main, the tag v0.2.0 and the release' 'Left: Scoop' "$finish_order"
    silent 'Done: all'
  done
}
case_report_nosum() {
  tagged
  released
  add 'Scoop' bucket/kronidas.json "$(bucket_file 0.2.0 "$(windows_sum "$packages")" "$(arm_sum "$packages")")"
  echo 'release download' > "$GH_STATE/fail"
  run report 0.2.0
  refused 'did not give SHA256SUMS.txt'
  says 'GitHub did not answer'
  silent 'Done:'
}
case_report_nolist() {
  tagged
  echo 'api releases' > "$GH_STATE/fail"
  run report 0.2.0
  refused 'did not list the releases'
  says 'GitHub did not answer'
  silent 'Done:'
}
case_report_noorigin() {
  nowhere
  run report 0.2.0
  refused 'origin did not answer'
  says 'GitHub did not answer'
  silent 'Done:'
}

# What is missing in a call is named, and nothing is done.
case_arguments() {
  local command line variable
  run
  refused 'next, check, commit, says, publish, scoop or report'
  run draft 0.2.0
  refused 'next, check, commit, says, publish, scoop or report'
  while read -r line; do
    read -ra command <<< "$line"
    run "${command[@]:1}"
    refused "${command[0]} is missing"
  done << EOF
VERSION check
COMMIT commit 0.2.0
PROGRAM says
FOLDER publish 0.2.0 $built
VERSION scoop
VERSION report
EOF
  while read -r line; do
    read -ra command <<< "$line"
    variable=${command[0]}
    (
      # The suite needs the two files, so only the script is left without the variable.
      cd "$clone"
      code=0
      out=$(env -u "$variable" bash tools/release.sh "${command[@]:1}" 2>&1) || code=$?
      [ "$code" = 1 ] || fail "code 1 without $variable" "code $code: $out"
      says "FAILED: $variable is missing"
      untouched
    )
  done << EOF
GITHUB_SHA check 0.2.0
GITHUB_REF check 0.2.0
GITHUB_OUTPUT check 0.2.0
GITHUB_REPOSITORY_OWNER check 0.2.0
GITHUB_TRIGGERING_ACTOR check 0.2.0
GH_REPO check 0.2.0
GITHUB_SHA commit 0.2.0 $built
GITHUB_SHA publish 0.2.0 $built $packages
GH_REPO publish 0.2.0 $built $packages
GH_REPO scoop 0.2.0 $packages
GH_REPO report 0.2.0
EOF
  run check 0.2.0 0.3.0
  refused 'too many arguments'
  run publish 0.2.0 main "$packages"
  refused 'is not a commit'
  rm "$clone/package.blood"
  run says "$home/program"
  refused 'package.blood'
  PUBLISH=yes run publish 0.2.0 "$built" "$packages"
  refused 'PUBLISH'
  REAL=yes run check 0.2.0
  refused 'REAL'
}

# What prepares the cases.

make_gh() {
  cat > "$bin/gh" << 'EOF'
#!/bin/bash
# Stands in for gh, without GitHub. It keeps its state in the folder $GH_STATE:
#   releases, prs  the lines that the real calls print after their --jq
#   assets/TAG     the files of a release, and notes/TAG its text
#   calls          one line for each call
#   fail           if it is there, the call that has to fail: api releases, api delete, api pulls, release create
#                  or release download. With release answer, the release is made and then the call fails, and with
#                  release answer and api releases, the next list of releases fails too
set -euo pipefail
stop() { echo "made-up gh: $1" >&2; exit 1; }
may_fail() { if [ -e "$GH_STATE/fail" ] && [ "$(cat "$GH_STATE/fail")" = "$1" ]; then stop "$1 has to fail"; fi; }

printf '%s\n' "$*" >> "$GH_STATE/calls"
releases=$GH_STATE/releases
list='.[] | "\(.tag_name) \(.draft) \(.id) \(.author.login)"'
pulls='.[] | select(.merged_at) | "\(.merge_commit_sha) \(.title) (#\(.number))"'

case $* in
  "api --paginate repos/$GH_REPO/releases --jq $list")
    may_fail 'api releases'
    cat "$releases"
    ;;
  "api --paginate repos/$GH_REPO/pulls?state=closed&base=main&per_page=100 --jq $pulls")
    may_fail 'api pulls'
    cat "$GH_STATE/prs"
    ;;
  "api --method DELETE repos/$GH_REPO/releases/"*)
    may_fail 'api delete'
    id=${4##*/}
    grep -q "^[^ ]* [^ ]* $id " "$releases" || stop "there is no release $id"
    sed -i "/^[^ ]* [^ ]* $id /d" "$releases"
    ;;
  'release create v'*)
    tag=$3 files=() notes='' verify=no
    shift 3
    while [ $# -gt 0 ]; do
      case $1 in
        --repo) [ "$2" = "$GH_REPO" ] || stop "another repository: $2"; shift ;;
        --title) shift ;;
        --notes-file) notes=$2; shift ;;
        --verify-tag) verify=yes ;;
        --latest) ;;
        -*) stop "it does not know $1" ;;
        *) files+=("$1") ;;
      esac
      shift
    done
    may_fail 'release create'
    if [ "$verify" = yes ]; then
      git ls-remote --exit-code origin "refs/tags/$tag" > /dev/null || stop "there is no tag $tag"
    fi
    ! grep -q "^$tag false " "$releases" || stop "$tag already has a release"
    mkdir -p "$GH_STATE/assets/$tag" "$GH_STATE/notes"
    cp "$notes" "$GH_STATE/notes/$tag"
    cp "${files[@]}" "$GH_STATE/assets/$tag"
    [ -z "$(tail -c 1 "$releases")" ] || echo >> "$releases"
    echo "$tag false $((1000 + $(wc -l < "$GH_STATE/calls"))) github-actions[bot]" >> "$releases"
    may_fail 'release answer'
    if [ -e "$GH_STATE/fail" ] && [ "$(cat "$GH_STATE/fail")" = 'release answer and api releases' ]; then
      echo 'api releases' > "$GH_STATE/fail"
      stop 'nothing answers any more'
    fi
    echo "https://github.com/$GH_REPO/releases/tag/$tag"
    ;;
  "release download v"*" --repo $GH_REPO --pattern SHA256SUMS.txt --dir "*)
    may_fail 'release download'
    mkdir -p "$9"
    cp "$GH_STATE/assets/$3/SHA256SUMS.txt" "$9"
    ;;
  *) stop "it does not know this call: $*" ;;
esac
EOF
  chmod +x "$bin/gh"
}

# The folder that each case gets a copy of. Its main has two pull requests, 2 and 4, and a commit of its own after 0.1.0.
make_world() {
  local tree
  place "$work/world"
  mkdir -p "$packages" "$GH_STATE"
  echo 'Windows' > "$packages/kronidas-windows-x64.zip"
  echo 'Windows ARM64' > "$packages/kronidas-windows-arm64.zip"
  echo 'Linux' > "$packages/kronidas-linux-x64.tar.gz"
  (cd "$packages" && sha256sum kronidas-* > SHA256SUMS.txt)

  git init -q --bare --object-format=sha1 "$origin"
  git -C "$origin" symbolic-ref HEAD refs/heads/main
  tree=$(git -C "$origin" mktree < /dev/null)
  first=$(git -C "$origin" -c user.name=Somebody -c user.email=somebody@example.com commit-tree -m Empty "$tree")
  set_ref refs/heads/main "$first"
  add 'First (#1)' .gitattributes '* text=auto eol=lf' package.blood "$(package_file 0.1.0)" \
    src/main.blood "$(main_file 0.1.0)" bucket/kronidas.json "$(bucket_file 0.1.0 "$before_sum" "$before_sum")" \
    tools/release.md "$notes" tools/release.sh "$(cat "$root/tools/release.sh")"
  first=$(at main)
  set_ref refs/tags/v0.1.0 "$first"
  add 'Second (#2)'
  second=$(at main)
  add 'Without a pull request'
  GIT_COMMITTER_DATE=2026-01-02T03:04:05+05:30 add 'Third (#4)'
  third=$(at main) start=$third
  git clone -q --no-local "$origin" "$clone"
  built=$(version_commit 0.2.0 "$start")

  echo 'v0.1.0 false 1 somebody' > "$GH_STATE/releases"
  printf '%s\n' "$third Third (#4)" "$second Second (#2)" "$first First (#1)" > "$GH_STATE/prs"
}

run_case() {
  name=$1
  told=
  trap 'stopped "$BASH_COMMAND"' EXIT
  cp -r "$work/world" "$work/$name"
  place "$work/$name"
  git -C "$clone" remote set-url origin "$origin"
  guard
  export GITHUB_REPOSITORY_OWNER=somebody GITHUB_TRIGGERING_ACTOR=somebody
  export GITHUB_SHA=$start GITHUB_REF=refs/heads/main GITHUB_OUTPUT=$home/output GITHUB_STEP_SUMMARY=$home/summary
  "case_${name//-/_}"
  told=yes
  echo "ok $name"
}

main() {
  local names=("$@") name good=0 most
  if [ $# = 0 ]; then mapfile -t names < <(declare -F | sed -n 's/^declare -f case_//p' | tr _ -); fi
  for name in "${names[@]}"; do
    declare -F "case_${name//-/_}" > /dev/null || { echo "FAILED: there is no case $name"; exit 1; }
  done

  # A workflow or a person can have any of these, and a token among them.
  unset "${!GIT_@}" "${!GITHUB_@}" "${!GH_@}" PUBLISH REAL FINISH
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  mkdir "$work/bin" "$work/gh" "$work/git" "$work/results"
  bin=$(cd "$work/bin" && pwd)
  # Git for Windows writes addresses as C:/..., so the folder has that form there.
  work=$(cd "$work" && { pwd -W 2> /dev/null || pwd; })
  : > "$work/gitconfig"
  export PATH=$bin:$PATH GH_TOKEN=none GH_CONFIG_DIR=$work/gh GH_REPO=somebody/kronidas
  export GIT_CONFIG_GLOBAL=$work/gitconfig GIT_CONFIG_NOSYSTEM=1 GIT_TEMPLATE_DIR=$work/git GIT_TERMINAL_PROMPT=0
  make_gh
  make_world
  guard

  most=$(nproc)
  for name in "${names[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$most" ]; do wait -n || true; done
    (run_case "$name") > "$work/results/$name" 2>&1 &
  done
  wait
  for name in "${names[@]}"; do
    cat "$work/results/$name"
    if grep -Fxq "ok $name" "$work/results/$name"; then good=$((good + 1)); fi
  done
  if [ "$good" != "${#names[@]}" ]; then
    echo "FAILED: $((${#names[@]} - good)) of ${#names[@]}"
    exit 1
  fi
  echo "ok: $good of ${#names[@]}"
}

main "$@"
