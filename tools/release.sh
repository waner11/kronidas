#!/bin/bash
# The steps of a release, which .github/workflows/release.yml takes. Run it in the root of a checkout whose
# origin is the repository. Only publish and scoop write to GitHub, and only with PUBLISH=true.
#
#   next                           Prints the last version with its last part plus one.
#   check VERSION                  Stops a wrong order, and writes the version and its commit to GITHUB_OUTPUT.
#                                  REAL=true: the order is not a try, so only the owner of the repository can
#                                  give it. FINISH=true: it ends an older one.
#   commit VERSION COMMIT          Leaves the checkout at the commit of the version, which has to be COMMIT.
#   says PROGRAM                   Stops unless PROGRAM --version prints the number of package.blood.
#   publish VERSION COMMIT FOLDER  Pushes the commit and its tag, and publishes the packages in FOLDER.
#   scoop VERSION [FOLDER]         Changes the Scoop file on main. FOLDER has the packages of a try.
#   report VERSION                 Says what of the version is done and what is left.
#
# GITHUB_SHA is the commit that the order started from, and GH_REPO the repository for gh.
set -euo pipefail
shopt -s inherit_errexit

bot='github-actions[bot]'
number='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

told=
fail() { told=yes; echo "FAILED: $1" >&2; exit 1; }

# The number of arguments, and the names of those that the command takes: given COUNT NAME... [NAME]
given() {
  local count=$1
  shift
  [ "$count" -le $# ] || fail "too many arguments"
  shift "$count"
  [ $# = 0 ] || [[ $1 == \[* ]] || fail "$1 is missing"
}
variables() { local name; for name; do [ -n "${!name-}" ] || fail "$name is missing"; done; }
is_true() {
  case ${!1:-false} in
    true) return 0 ;;
    false) return 1 ;;
    *) fail "$1 is ${!1@Q}, and not true or false" ;;
  esac
}
a_version() { [[ $1 =~ $number ]] || fail "${1@Q} is not a version such as 1.2.3"; }
a_commit() { [[ $1 =~ ^[0-9a-f]{40}$ ]] || fail "${1@Q} is not a commit"; }

# Writes standard input to the output and to the summary of the run.
tell() { tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"; }
left_out() { printf ' %q' "$@"; echo; }
to_finish() { echo "to end it: gh workflow run release.yml -f version=$1 -f finish=true"; }

# Versions.

package_version() { sed -n 's/^    version: "\(.*\)"$/\1/p'; }
program_version() { sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p'; }
bucket_version() { sed -n 's/^    "version": "\(.*\)",$/\1/p'; }

# Prints the versions among the tags of standard input, the last one at the end.
versions() {
  local tag
  while read -r tag; do
    if [[ $tag == v* && ${tag#v} =~ $number ]]; then echo "${tag#v}"; fi
  done | sort -Vu
}
greater() {
  local last
  last=$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1) || fail "the versions $1 and $2 were not compared"
  [ "$1" != "$2" ] && [ "$last" = "$1" ]
}

# What GitHub has.

list_origin() { git ls-remote origin refs/heads/main 'refs/tags/*'; }
list_releases() {
  gh api --paginate "repos/$GH_REPO/releases" --jq '.[] | "\(.tag_name) \(.draft) \(.id) \(.author.login)"'
}
read_origin() { refs=$(list_origin) || fail "origin did not answer"; }
read_releases() { releases=$(list_releases) || fail "GitHub did not list the releases"; }

# Prints the commit of a branch or a tag in $refs, or nothing.
commit_of() {
  local commit ref
  while read -r commit ref; do
    if [ "$ref" = "$1" ]; then echo "$commit"; fi
  done <<< "$refs"
}
last_version() { sed -n 's|^[0-9a-f]*\trefs/tags/||p' <<< "$refs" | versions | tail -n 1; }
stop_if_newer() {
  local last
  last=$(last_version)
  if greater "$last" "$1"; then fail "there is a newer version, $last, so $1 does not come out any more"; fi
}

# Takes from $releases what the version has: published, its drafts by the workflow and the one of a person.
find_release() {
  local tag draft id author
  published=no own_drafts=() draft_of_person=''
  while read -r tag draft id author; do
    if [ "$tag" != "v$1" ]; then continue; fi
    case $draft:$author in
      "false:"*) published=yes ;;
      "true:$bot") own_drafts+=("$id") ;;
      "true:"*) draft_of_person="$id of $author" ;;
      *) fail "GitHub listed a release that is not understood: $tag $draft $id $author" ;;
    esac
  done <<< "$releases"
}
has_release() { [ "$published" = yes ] || [ -n "$draft_of_person" ] || [ ${#own_drafts[@]} != 0 ]; }

# Commits.

# Commits only those files: save MESSAGE FILE...
save() {
  local message=$1 mail='41898282+github-actions[bot]@users.noreply.github.com'
  shift
  GIT_AUTHOR_NAME=$bot GIT_AUTHOR_EMAIL=$mail GIT_COMMITTER_NAME=$bot GIT_COMMITTER_EMAIL=$mail \
    git -c commit.gpgsign=false commit -q --allow-empty -m "$message" -- "$@" || fail "there is no commit '$message'"
}

# Leaves the checkout at a new commit with the number of the version, which is not on GitHub yet.
make_commit() {
  local version=$1 date
  git checkout -q --detach "$GITHUB_SHA" || fail "the checkout does not have $GITHUB_SHA"
  sed -i "s/^    version: \".*\"\$/    version: \"$version\"/" package.blood
  sed -i "s/^pub const VERSION: str = \".*\"\$/pub const VERSION: str = \"$version\"/" src/main.blood
  [ "$(package_version < package.blood)" = "$version" ] || fail "package.blood does not have the line of the version once"
  [ "$(program_version < src/main.blood)" = "$version" ] || fail "src/main.blood does not have the line of VERSION once"
  # Each job makes this commit by itself. With any other date, each one would have another SHA.
  date=$(git show -s --format=%cI "$GITHUB_SHA")
  GIT_AUTHOR_DATE=$date GIT_COMMITTER_DATE=$date save "Kronidas $version" package.blood src/main.blood
}
stop_unless_at() {
  local head
  head=$(git rev-parse HEAD)
  [ "$head" = "$2" ] || fail "the commit of $1 is $head and not $2"
}

# COMMIT is on main and has the number of the version: made_here COMMIT VERSION
made_here() {
  local main
  main=$(commit_of refs/heads/main)
  [ "$(git cat-file -t "$1")" = commit ] &&
    git merge-base --is-ancestor "$1" "$main" &&
    [ "$(git show "$1:package.blood" | package_version)" = "$2" ] &&
    [ "$(git show "$1:src/main.blood" | program_version)" = "$2" ]
}

# The commands.

next() {
  local last
  given $#
  read_origin
  last=$(last_version)
  [ -n "$last" ] || fail "origin has no tag such as v1.2.3"
  echo "${last%.*}.$((${last##*.} + 1))"
}

check() {
  given $# VERSION
  variables GITHUB_SHA GITHUB_REF GITHUB_OUTPUT GITHUB_REPOSITORY_OWNER GITHUB_TRIGGERING_ACTOR GH_REPO
  local version=$1 real=no finish=no commit last
  a_version "$version"
  if is_true REAL; then real=yes; fi
  if is_true FINISH; then finish=yes; fi
  read_origin
  read_releases
  find_release "$version"
  commit=$(commit_of "refs/tags/v$version")

  [ "$real" = no ] || [ "$GITHUB_REF" = refs/heads/main ] ||
    fail "a version comes out only from main, and this order is from $GITHUB_REF"
  # Everybody who can write to the repository can start the workflow.
  [ "$real" = no ] || [ "$GITHUB_TRIGGERING_ACTOR" = "$GITHUB_REPOSITORY_OWNER" ] ||
    fail "only the owner, $GITHUB_REPOSITORY_OWNER, gives this order, and it is from $GITHUB_TRIGGERING_ACTOR"
  if [ "$finish" = yes ]; then
    [ -n "$commit" ] || fail "there is no tag v$version, so there is nothing to finish"
    git fetch -q origin refs/heads/main "refs/tags/v$version" || fail "origin did not answer"
    made_here "$commit" "$version" ||
      fail "the tag v$version is not of this workflow: it is not a commit of main with that number"
    stop_if_newer "$version"
  else
    [ -z "$commit" ] || fail "v$version is already there. If something of it is left, $(to_finish "$version")"
    ! has_release || fail "$version already has a release"
    last=$(last_version)
    [ -n "$last" ] || fail "origin has no tag such as v1.2.3"
    greater "$version" "$last" || fail "$version is not greater than $last, the last version"
    [ "$real" = no ] || [ "$(commit_of refs/heads/main)" = "$GITHUB_SHA" ] ||
      fail "main moved after this order, so start it again"
    make_commit "$version"
    commit=$(git rev-parse HEAD)
  fi
  printf 'version=%s\ncommit=%s\n' "$version" "$commit" >> "$GITHUB_OUTPUT"
  echo "$version is the commit $commit"
}

commit() {
  given $# VERSION COMMIT
  variables GITHUB_SHA
  local version=$1 commit=$2
  a_version "$version"
  a_commit "$commit"
  read_origin
  if [ "$(commit_of "refs/tags/v$version")" = "$commit" ]; then
    git fetch -q --depth 1 origin "refs/tags/v$version" || fail "origin did not answer"
    git checkout -q --detach FETCH_HEAD
  else
    make_commit "$version"
  fi
  stop_unless_at "$version" "$commit"
  echo "The checkout is at $commit, the commit of $version"
}

says() {
  given $# PROGRAM
  local version said
  version=$(package_version < package.blood)
  a_version "$version"
  said=$("$1" --version) || fail "$1 did not say its version"
  [ "$said" = "kronidas $version" ] || fail "$1 says '$said' and not 'kronidas $version'"
  echo "$said"
}

check_packages() {
  local names
  (cd "$1" && sha256sum -c --strict SHA256SUMS.txt) || fail "the packages do not match SHA256SUMS.txt"
  # The check above says nothing of a package that is not in the file.
  names=$(sed 's/^[^ ]* [ *]//' "$1/SHA256SUMS.txt" | LC_ALL=C sort)
  [ "$names" = $'kronidas-linux-x64.tar.gz\nkronidas-windows-arm64.zip\nkronidas-windows-x64.zip' ] ||
    fail "SHA256SUMS.txt does not have one sum for each package and nothing else"
}

# Writes the text of the release to the file $text: what was merged since the last one, and tools/release.md.
write_text() {
  local version=$1 commit=$2 published_ones one previous='' commits pulls title any=no
  local -A titles=()
  published_ones=$({ sed -n 's/^\([^ ]*\) false .*/\1/p' <<< "$releases"; echo "v$version"; } | versions)
  while read -r one; do
    if [ "$one" = "$version" ]; then break; fi
    previous=$one
  done <<< "$published_ones"
  [ -n "$previous" ] || fail "no release came out before $version, so its changes are not known"

  commits=$(git rev-list --reverse "refs/tags/v$previous..$commit") || fail "the checkout does not have what came after v$previous"
  pulls=$(gh api --paginate "repos/$GH_REPO/pulls?state=closed&base=main&per_page=100" \
    --jq '.[] | select(.merged_at) | "\(.merge_commit_sha) \(.title) (#\(.number))"') || fail "GitHub did not list the pull requests"
  while read -r one title; do
    if [ -n "$one" ]; then titles[$one]=$title; fi
  done <<< "$pulls"
  {
    echo "### Changes since $previous"
    for one in $commits; do
      if [ -n "${titles[$one]-}" ]; then
        printf '%s\n' "- ${titles[$one]}"
        any=yes
      fi
    done
    [ "$any" = yes ] || echo "- No pull request was merged since then."
    echo
    cat tools/release.md
  } > "$text"
}

publish() {
  given $# VERSION COMMIT FOLDER
  variables GITHUB_SHA GH_REPO
  local version=$1 commit=$2 folder=$3 writes=no tag id text=$scratch/text push create
  a_version "$version"
  a_commit "$commit"
  if is_true PUBLISH; then writes=yes; fi
  check_packages "$folder"
  read_origin
  read_releases
  find_release "$version"
  tag=$(commit_of "refs/tags/v$version")

  if [ -z "$tag" ]; then
    ! has_release || fail "$version already has a release, published or a draft, and no tag"
    stop_if_newer "$version"
    [ "$writes" = no ] || [ "$(commit_of refs/heads/main)" = "$GITHUB_SHA" ] ||
      fail "main moved while this ran, so nothing was published: start it again"
    make_commit "$version"
    stop_unless_at "$version" "$commit"
  else
    [ "$tag" = "$commit" ] || fail "the tag v$version is the commit $tag and not $commit"
    if [ "$published" = yes ]; then
      echo "$version is already published"
      return
    fi
    stop_if_newer "$version"
    [ -z "$draft_of_person" ] || fail "$version has the draft $draft_of_person: publish it or delete it by hand"
    git fetch -q origin "refs/tags/v$version" || fail "origin did not answer"
  fi
  write_text "$version" "$commit"

  push=(git push --atomic origin "$commit:refs/heads/main" "$commit:refs/tags/v$version")
  # Without --latest, GitHub goes by the date of the commit, and the installers take the latest release.
  create=(gh release create "v$version" --repo "$GH_REPO" --verify-tag --latest --title "Kronidas $version"
    --notes-file "$text" "$folder/kronidas-windows-x64.zip" "$folder/kronidas-windows-arm64.zip"
    "$folder/kronidas-linux-x64.tar.gz" "$folder/SHA256SUMS.txt")
  if [ "$writes" = no ]; then
    tell < "$text"
    echo
    echo "Left out, because PUBLISH is not true:"
    [ -n "$tag" ] || left_out "${push[@]}"
    for id in "${own_drafts[@]}"; do left_out gh api --method DELETE "repos/$GH_REPO/releases/$id"; done
    left_out "${create[@]}"
    return
  fi

  if [ -z "$tag" ]; then
    "${push[@]}" || echo "git push ended with an error"
    # The answer of a push can be lost after it arrived, so only what origin has now counts.
    refs=$(git ls-remote origin refs/heads/main "refs/tags/v$version") ||
      fail "origin did not answer after the push, which may have arrived. If the tag v$version is there, $(to_finish "$version")"
    if [ "$(commit_of "refs/tags/v$version")" != "$commit" ]; then
      [ "$(commit_of refs/heads/main)" = "$GITHUB_SHA" ] ||
        fail "nothing was published: main moved while this ran, so start it again"
      fail "nothing was published: the push was refused"
    fi
  fi
  # A runner that died while it made the release left them.
  for id in "${own_drafts[@]}"; do
    gh api --method DELETE "repos/$GH_REPO/releases/$id" ||
      fail "the draft $id was not deleted, and the release was not made; $(to_finish "$version")"
  done
  if ! "${create[@]}"; then
    echo "gh release create ended with an error"
    # Its answer can be lost too, after the release came out.
    releases=$(list_releases) || fail "GitHub did not answer after the release, which may be out; $(to_finish "$version")"
    find_release "$version"
    [ "$published" = yes ] || fail "main has $version and its tag, but the release was not made; $(to_finish "$version")"
  fi
}

# Puts in $sum and $arm_sum the sums of the Windows packages in that SHA256SUMS.txt.
read_sum() {
  sum=$(sed -n 's/^\([0-9a-f]*\) [ *]kronidas-windows-x64\.zip$/\1/p' "$1") || fail "$1 was not read"
  [[ $sum =~ ^[0-9a-f]{64}$ ]] || fail "$1 does not have one sum of kronidas-windows-x64.zip"
  arm_sum=$(sed -n 's/^\([0-9a-f]*\) [ *]kronidas-windows-arm64\.zip$/\1/p' "$1") || fail "$1 was not read"
  [[ $arm_sum =~ ^[0-9a-f]{64}$ ]] || fail "$1 does not have one sum of kronidas-windows-arm64.zip"
}

# Downloads the sums of the files that people get, because two builds of a commit have other bytes.
download_sums() { gh release download "v$1" --repo "$GH_REPO" --pattern SHA256SUMS.txt --dir "$scratch"; }

# Puts in $lines what the Scoop file says of the version: the number, its addresses and $sum and $arm_sum.
offer_lines() {
  lines=("    \"version\": \"$1\","
    "            \"url\": \"https://github.com/$GH_REPO/releases/download/v$1/kronidas-windows-x64.zip\","
    "            \"hash\": \"$sum\""
    "            \"url\": \"https://github.com/$GH_REPO/releases/download/v$1/kronidas-windows-arm64.zip\","
    "            \"hash\": \"$arm_sum\"")
}
# The file has each of $lines once. If not, $absent is the first one that it does not.
has_lines() {
  for absent in "${lines[@]}"; do [ "$(grep -Fxc -- "$absent" "$1")" = 1 ] || return 1; done
}

# Writes to the file $offer the Scoop file of the checkout with the version, its addresses and $sum and $arm_sum.
write_offer() {
  local lines absent
  offer_lines "$1"
  awk -v version="${lines[0]}" -v url64="${lines[1]}" -v hash64="${lines[2]}" \
      -v urlarm="${lines[3]}" -v hasharm="${lines[4]}" '
    /^    "version": ".*",$/ { print version; next }
    /^            "url": ".*\/v[0-9.]*\/kronidas-windows-x64\.zip",$/ { print url64; arch = "64bit"; next }
    /^            "url": ".*\/v[0-9.]*\/kronidas-windows-arm64\.zip",$/ { print urlarm; arch = "arm64"; next }
    /^            "hash": ".*"$/ && arch == "64bit" { print hash64; arch = ""; next }
    /^            "hash": ".*"$/ && arch == "arm64" { print hasharm; arch = ""; next }
    { print }
  ' bucket/kronidas.json > "$offer"
  has_lines "$offer" || fail "bucket/kronidas.json does not have the place of this line once: $absent"
}

scoop() {
  given $# VERSION '[FOLDER]'
  variables GH_REPO
  local version=$1 offer=$scratch/bucket sum arm_sum there change
  a_version "$version"
  if ! is_true PUBLISH; then
    [ -n "${2-}" ] || fail "FOLDER is missing"
    read_sum "$2/SHA256SUMS.txt"
    write_offer "$version"
    change=$(diff -u --label bucket/kronidas.json --label bucket/kronidas.json bucket/kronidas.json "$offer") ||
      [ $? = 1 ] || fail "the change of bucket/kronidas.json is not known"
    printf '%s\n' '```diff' "$change" '```' | tell
    echo "Left out, because PUBLISH is not true: the commit with this change and its push to main"
    return
  fi

  read_releases
  find_release "$version"
  [ "$published" = yes ] || fail "$version is not published, so Scoop cannot offer it"
  download_sums "$version" || fail "the release did not give SHA256SUMS.txt; $(to_finish "$version")"
  read_sum "$scratch/SHA256SUMS.txt"
  for _ in 1 2 3 4 5; do
    git fetch -q origin refs/heads/main || fail "origin did not answer"
    git checkout -q --detach FETCH_HEAD
    there=$(bucket_version < bucket/kronidas.json)
    a_version "$there"
    if greater "$there" "$version"; then
      echo "Scoop already offers $there, which is newer"
      return
    fi
    write_offer "$version"
    if cmp -s "$offer" bucket/kronidas.json; then
      echo "Scoop already offers $version"
      return
    fi
    cp "$offer" bucket/kronidas.json
    save "Offer Kronidas $version through Scoop" bucket/kronidas.json
    if git push origin HEAD:refs/heads/main; then
      echo "Scoop offers $version"
      return
    fi
  done
  fail "the push of the Scoop file was refused five times; $(to_finish "$version")"
}

unknown() {
  echo "GitHub did not answer, so what is done and what is left is not known. Run this job again." | tell
  fail "$1"
}
report() {
  given $# VERSION
  variables GH_REPO
  local version=$1 there scoop=wrong sum arm_sum lines absent
  a_version "$version"
  refs=$(list_origin) || unknown "origin did not answer"
  releases=$(list_releases) || unknown "GitHub did not list the releases"
  find_release "$version"
  if [ -z "$(commit_of "refs/tags/v$version")" ]; then
    echo "Done: nothing was published. main, the tags and the releases are as they were." | tell
  elif [ "$published" = no ]; then
    printf '%s\n\n' "Done: main and the tag v$version." "Left: the release and Scoop; $(to_finish "$version")" | tell
  else
    git fetch -q --depth 1 origin main || unknown "origin did not answer"
    git show FETCH_HEAD:bucket/kronidas.json > "$scratch/bucket"
    there=$(bucket_version < "$scratch/bucket")
    a_version "$there"
    if greater "$there" "$version"; then
      scoop=right
    elif [ "$there" = "$version" ]; then
      download_sums "$version" || unknown "the release did not give SHA256SUMS.txt"
      read_sum "$scratch/SHA256SUMS.txt"
      offer_lines "$version"
      if has_lines "$scratch/bucket"; then scoop=right; fi
    fi
    if [ "$scoop" = wrong ]; then
      printf '%s\n\n' "Done: main, the tag v$version and the release." "Left: Scoop; $(to_finish "$version")" | tell
    else
      echo "Done: all. $version is published, and Scoop offers $there." | tell
    fi
  fi
}

main() {
  local command=${1-}
  [ $# = 0 ] || shift
  scratch=$(mktemp -d)
  # A command that fails without a reason of its own is named.
  trap '[ $? = 0 ] || [ "$told" ] || echo "FAILED: an error came from: $BASH_COMMAND" >&2; rm -rf "$scratch"' EXIT
  case $command in
    next) next "$@" ;;
    check) check "$@" ;;
    commit) commit "$@" ;;
    says) says "$@" ;;
    publish) publish "$@" ;;
    scoop) scoop "$@" ;;
    report) report "$@" ;;
    *) fail "the command has to be next, check, commit, says, publish, scoop or report" ;;
  esac
}

# In one line, so that bash reads no more of this file after commit and scoop check out another one.
main "$@"; exit $?
