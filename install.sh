#!/bin/sh
# Installs the latest release of Kronidas for the person who runs it, or brings the one that is there up to date.
# usage: curl -fsSL https://raw.githubusercontent.com/waner11/kronidas/main/install.sh | sh
# To uninstall, end that line with: | sh -s -- --uninstall
set -eu
umask 022

say() { printf '%s\n' "$1"; }

fail() {
  if [ "$swapped" ]; then
    say "Kronidas $version is in $folder but not finished ($1). Run the same line again." >&2
  elif [ "$uninstalling" ]; then
    say "Kronidas was not uninstalled: $1" >&2
  elif finished && [ -f "$program" ]; then
    say "Kronidas was not updated, and the version that was there still works: $1" >&2
  else
    say "Kronidas was not installed: $1" >&2
  fi
  exit 1
}

not_ours() { fail "$1 is not from this script. Move it somewhere else and run the same line again"; }

clean() {
  if [ "$work" ]; then rm -rf "$work"; fi
  if [ "$made" ]; then rm -rf "$folder.new"; fi
}

finished() { [ -f "$folder/installed.txt" ] && [ "$(tail -n 1 "$folder/installed.txt")" = "done" ]; }

# Something else can have deleted one later, so the record alone does not say that they are there.
files_there() {
  while IFS= read -r line || [ "$line" ]; do
    case $line in
      'file '*) [ -e "$folder/${line#file }" ] || return 1 ;;
    esac
  done < "$folder/installed.txt"
}

state() {
  if [ -L "$1" ]; then
    echo foreign
  elif [ ! -e "$1" ]; then
    echo absent
  elif [ -f "$1/installed.txt" ]; then
    echo ours
  elif [ -d "$1" ] && names=$(ls -A "$1") && [ -z "$names" ]; then
    echo empty
  else
    echo foreign
  fi
}

bad_record() {
  advice=
  if [ -z "$uninstalling" ]; then advice=". Move that folder somewhere else and run the same line again"; fi
  fail "$1/installed.txt cannot be read: $2$advice"
}

check_record() {
  last=
  has_version=
  has_sum=
  while IFS= read -r line || [ "$line" ]; do
    good=
    case $line in
      'file '*/* | 'file '*..* | 'file .' | 'file ') ;;
      'version '*) good=yes has_version=yes ;;
      'file '* | done) good=yes ;;
      'sum '*[!0-9a-f]*) ;;
      'sum '*) if [ ${#line} = 68 ]; then good=yes has_sum=yes; fi ;;
    esac
    if [ -z "$good" ] || [ "$last" = "done" ]; then bad_record "$1" "$line"; fi
    last=$line
  done < "$1/installed.txt"
  if [ -z "$has_version" ] || [ -z "$has_sum" ]; then bad_record "$1" "it has no version or no sum"; fi
}

check_files() {
  stranger=$(ls -A "$1" | while IFS= read -r name; do
    if [ "$name" != installed.txt ] && ! grep -Fxq -- "file $name" "$1/installed.txt"; then
      say "$name"
      break
    fi
  done)
  if [ "$stranger" ]; then not_ours "$1/$stranger"; fi
}

delete_by_record() {
  while IFS= read -r line || [ "$line" ]; do
    case $line in
      'file '*) rm -f "$1/${line#file }" || fail "$1/${line#file } could not be deleted" ;;
    esac
  done < "$1/installed.txt"
  rm -f "$1/installed.txt" || fail "$1/installed.txt could not be deleted"
  rmdir "$1" 2> /dev/null || true
}

link_is_ours() { [ "$(readlink "$link")" = "$program" ]; }
entry_is_ours() { [ -f "$entry" ] && grep -Fxq "Exec=\"$program\"" "$entry"; }

check_person() {
  case ${HOME:-} in
    /*) ;;
    *) fail "HOME is not the full address of a folder" ;;
  esac
  if [ "$(id -u)" = 0 ] && [ "${SUDO_USER:-}" ]; then fail "run it without sudo"; fi
}

# Without these two instructions the program ends as soon as it starts. Where Linux does not list what the
# processor can do, this goes on.
check_arm() {
  able=$(sed -n '/^Features/{s/^[^:]*: *//p;q;}' /proc/cpuinfo 2> /dev/null) || able=
  for feature in atomics asimddp; do
    case " $able " in
      '  ' | *" $feature "*) ;;
      *)
        fail "this processor is too old for the package, which needs one like that of a Raspberry Pi 5 or an AWS Graviton2, or newer"
        ;;
    esac
  done
}

check_system() {
  system=$(uname -s)
  processor=$(uname -m)
  case "$system $processor" in
    'Linux x86_64') package=kronidas-linux-x64 ldconfig_name=x86-64 ;;
    'Linux aarch64') package=kronidas-linux-arm64 ldconfig_name=AArch64 ;;
    *)
      fail "there is no package for $system $processor. There is one for Windows x64, one for Linux x86-64 and one for Linux aarch64"
      ;;
  esac
  if [ "$processor" = aarch64 ]; then check_arm; fi
  glibc=$(getconf GNU_LIBC_VERSION 2> /dev/null) || glibc=
  case $glibc in
    'glibc '*) glibc=${glibc#glibc } ;;
    *) fail "this system does not use glibc, and the package needs it" ;;
  esac
  check_person
  case $folder in
    *'"'* | *'`'* | *'$'* | *'\'* | *%* | *'
'*) fail "$folder has a sign that an entry of the menu cannot have: \" \` \$ \\ % or a line break" ;;
  esac
  for tool in curl tar gzip sha256sum ldd; do
    command -v "$tool" > /dev/null || fail "it needs $tool, which is not here"
  done
}

# Puts in order what a run that was cut short left. When uninstalling, what is not ours stays as it is.
leftovers() {
  new=$(state "$folder.new")
  old=$(state "$folder.old")
  if [ -z "$uninstalling" ]; then
    if [ "$new" = foreign ]; then not_ours "$folder.new"; fi
    if [ "$old" = foreign ]; then not_ours "$folder.old"; fi
  fi
  case $new in
    empty | ours) rm -rf "$folder.new" || fail "$folder.new could not be deleted" ;;
  esac
  case $old in
    empty) rmdir "$folder.old" || fail "$folder.old could not be deleted" ;;
    ours)
      case $(state "$folder") in
        absent | empty) mv -fT "$folder.old" "$folder" || in_use ;;
        ours)
          check_record "$folder"
          check_record "$folder.old"
          if [ -z "$uninstalling" ]; then check_files "$folder.old"; fi
          delete_by_record "$folder.old"
          ;;
      esac
      ;;
  esac
}

in_use() { fail "something is using $folder. Close Kronidas and any console that is in that folder"; }

ownership() {
  case $(state "$folder") in
    foreign) not_ours "$folder" ;;
    ours)
      check_record "$folder"
      check_files "$folder"
      ;;
  esac
  if [ -e "$link" ] || [ -L "$link" ]; then link_is_ours || not_ours "$link"; fi
  if [ -e "$entry" ] || [ -L "$entry" ]; then entry_is_ours || not_ours "$entry"; fi
}

reason() { sed -n "$1" "$work/error"; }

download() { curl -fsSL --retry 3 -o "$2" "$1" 2> "$work/error" || fail "$1 did not download ($(reason '$p'))"; }

find_release() {
  from=${KRONIDAS_INSTALL_FROM:-}
  if [ "$from" ]; then
    from=${from%/}
    version=${from##*/}
    version=${version#v}
    say "Taking the packages from $from"
    return
  fi
  latest=$site/releases/latest
  address=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$latest" 2> "$work/error") ||
    fail "$latest did not download ($(reason '$p'))"
  case $address in
    */releases/tag/v*) version=${address##*/releases/tag/v} ;;
  esac
  case $version in
    '' | *[!0-9A-Za-z.+-]*) fail "GitHub shows no published release" ;;
  esac
  from=$site/releases/download/v$version
}

find_sum() {
  download "$from/SHA256SUMS.txt" "$work/SHA256SUMS.txt"
  grep -q "$package\.tar\.gz\$" "$work/SHA256SUMS.txt" ||
    fail "Kronidas $version has no package for $system $processor"
  sum=$(grep -E "^[0-9a-f]{64} [ *]$package\.tar\.gz\$" "$work/SHA256SUMS.txt" || true)
  case $sum in
    '' | *'
'*) fail "SHA256SUMS.txt does not have one sum for $package.tar.gz" ;;
  esac
  sum=${sum%% *}
}

# The files go beside the folder, with a record from the start, so that the next run knows whose they are.
unpack() {
  download "$from/$package.tar.gz" "$work/$package.tar.gz"
  have=$(sha256sum < "$work/$package.tar.gz")
  if [ "${have%% *}" != "$sum" ]; then
    fail "the sum of $package.tar.gz is not the one in SHA256SUMS.txt"
  fi
  mkdir -p "$data" || fail "$data could not be made"
  mkdir "$folder.new" || fail "$folder.new could not be made"
  made=yes
  record=$folder.new/installed.txt
  printf 'version %s\nsum %s\n' "$version" "$sum" > "$record" || fail "$record could not be written"
  tar -xzf "$work/$package.tar.gz" -C "$folder.new" --strip-components=1 --no-same-owner "$package" \
    2> "$work/error" || fail "$package.tar.gz did not unpack ($(reason 1p))"
  if [ ! -x "$folder.new/kronidas" ]; then fail "$package.tar.gz did not unpack (kronidas is not in it)"; fi
  ls -A "$folder.new" > "$work/names"
  while IFS= read -r name; do
    if [ -L "$folder.new/$name" ] || [ ! -f "$folder.new/$name" ]; then
      fail "$package.tar.gz did not unpack ($name is not a file)"
    fi
    if [ "$name" != installed.txt ]; then
      printf 'file %s\n' "$name" >> "$record" || fail "$record could not be written"
    fi
  done < "$work/names"
}

check_glibc() {
  libraries=$(ldd "$1" 2>&1) && readable=yes || readable=
  needed=$(say "$libraries" | sed -n "s/.*version \`GLIBC_\([0-9.]*\)' not found.*/\1/p" | sort -V | tail -n 1)
  if [ "$needed" ]; then fail "this system has glibc $glibc and Kronidas needs $needed"; fi
  case $libraries in
    *'=> not found'*) ;;
    *) if [ -z "$readable" ]; then fail "ldd cannot read the program ($libraries)"; fi ;;
  esac
}

package_of() {
  case $1 in
    libfontconfig.so.1) echo libfontconfig1 ;;
    libfreetype.so.6) echo libfreetype6 ;;
    libharfbuzz.so.0) echo libharfbuzz0b ;;
    libwayland-client.so.0) echo libwayland-client0 ;;
    libxcb.so.1) echo libxcb1 ;;
    libxcb-randr.so.0) echo libxcb-randr0 ;;
    libxkbcommon.so.0) echo libxkbcommon0 ;;
    libgcc_s.so.1) echo libgcc-s1 ;;
  esac
}

has_driver() {
  for driver in /usr/share/vulkan/icd.d/*.json /usr/local/share/vulkan/icd.d/*.json /etc/vulkan/icd.d/*.json; do
    if [ -e "$driver" ]; then return 0; fi
  done
  return 1
}

has_font() {
  if command -v fc-list > /dev/null; then
    [ "$(fc-list :spacing=mono family)" ]
  else
    find /usr/share/fonts /usr/local/share/fonts "$home/.local/share/fonts" "$home/.fonts" \
      \( -name '*[Mm]ono*.ttf' -o -name '*[Mm]ono*.otf' \) 2> /dev/null | grep -q .
  fi
}

lacks() {
  missing=${missing:+$missing, }$1
  packages=$packages${2:+ $2}
}

find_missing() {
  missing=
  packages=
  for library in $(ldd "$1" 2>&1 | sed -n 's/^[^a-z]*\([^ ]*\) => not found.*/\1/p' | sort -u); do
    known=$(package_of "$library")
    if [ "$known" ]; then
      lacks "$library" "$known"
    else
      lacks "$library (its package is not known to this script)" ""
    fi
  done
  # Kronidas opens Vulkan by itself while it runs, so ldd does not name it.
  PATH=$PATH:/usr/sbin:/sbin ldconfig -p 2> /dev/null | grep -q "libvulkan\.so\.1 (.*$ldconfig_name" ||
    lacks libvulkan.so.1 libvulkan1
  has_driver || lacks "a Vulkan driver" mesa-vulkan-drivers
  has_font || lacks "a font with letters of one width" fonts-dejavu-core
  apt_line=
  if [ "$packages" ] && has_apt; then
    root='sudo '
    if [ "$(id -u)" = 0 ]; then root=; fi
    apt_line="${root}apt-get update && ${root}apt-get install -y$packages"
  fi
}

has_apt() {
  command -v apt-get > /dev/null && is_debian
}

is_debian() (
  unset ID ID_LIKE
  . /etc/os-release
  case " ${ID:-} ${ID_LIKE:-} " in
    *' debian '* | *' ubuntu '*) exit 0 ;;
  esac
  exit 1
) 2> /dev/null

say_missing() {
  if [ "$missing" ]; then say "Kronidas needs these to open, and they are missing: $missing"; fi
  if [ "$apt_line" ]; then say "$apt_line"; fi
}

offer_packages() {
  if [ -z "$apt_line" ]; then return; fi
  if [ "$root" ] && ! command -v sudo > /dev/null; then return; fi
  # In a subshell, because dash ends when a redirection fails.
  if ! ( : < /dev/tty ) 2> /dev/null; then return; fi
  say_missing
  printf 'Run it now? [y/N] '
  read -r answer < /dev/tty || answer=
  case $answer in
    [Yy] | [Yy][Ee][Ss]) ;;
    *) return ;;
  esac
  # The standard input is this script, so apt-get must not read it.
  sh -c "$apt_line" < /dev/null ||
    fail "the packages did not install. Run the line above by hand, then this one again"
  find_missing "$1"
  if [ "$packages" ]; then fail "these are still missing: $missing"; fi
}

# From here to the end a signal would leave the work half done, so it waits.
swap() {
  trap '' INT TERM HUP
  before=$(state "$folder")
  if [ "$before" = ours ]; then mv -fT "$folder" "$folder.old" || in_use; fi
  if ! mv -fT "$folder.new" "$folder"; then
    if [ "$before" = ours ]; then mv -fT "$folder.old" "$folder" || true; fi
    in_use
  fi
  made=
  swapped=yes
}

write_entry() {
  icon=
  if [ -f "$folder/kronidas.svg" ]; then
    icon="Icon=$folder/kronidas.svg
"
  fi
  printf '%s' "[Desktop Entry]
Type=Application
Name=Kronidas
Comment=A light terminal with tabs, groups and split panes
Exec=\"$program\"
${icon}Terminal=false
Categories=System;TerminalEmulator;
StartupWMClass=Kronidas
" > "$entry"
}

finish() {
  mkdir -p "$home/.local/bin" || fail "$home/.local/bin could not be made"
  ln -sfn "$program" "$link" || fail "$link could not be written"
  mkdir -p "$data/applications" || fail "$data/applications could not be made"
  # Half an entry would look like one of another program to the next run.
  write_entry || { rm -f "$entry"; fail "$entry could not be written"; }
  say "done" >> "$folder/installed.txt" || fail "$folder/installed.txt could not be written"
  if [ "$before" = ours ]; then delete_by_record "$folder.old"; fi
}

install() {
  check_system
  leftovers
  ownership
  work=$(mktemp -d) || fail "there is no place for temporary files"
  find_release
  find_sum
  if finished && grep -Fxq "sum $sum" "$folder/installed.txt" && files_there; then
    say "Kronidas $version is already installed in $folder. Nothing changed."
    find_missing "$program"
    say_missing
    return
  fi
  unpack
  check_glibc "$folder.new/kronidas"
  find_missing "$folder.new/kronidas"
  offer_packages "$folder.new/kronidas"
  swap
  finish
  say "Kronidas $version is installed in $folder."
  say "Start it from the menu of applications, or with kronidas in a new console."
  say "It added the link $link and the entry $entry."
  case :$PATH: in
    *":$home/.local/bin:"*) ;;
    *)
      say '~/.local/bin is not in your PATH. Add this to the start-up file of your shell: export PATH="$HOME/.local/bin:$PATH"'
      if is_debian; then say "Ubuntu and Debian do it by themselves the next time you sign in."; fi
      ;;
  esac
  say_missing
}

uninstall() {
  check_person
  leftovers
  if [ "$(state "$folder")" != ours ]; then
    say "This script has not installed Kronidas here. Nothing changed."
    return
  fi
  check_record "$folder"
  # Without its last line, "done", the next run knows that this one was cut short.
  if finished; then truncate -s -5 "$folder/installed.txt" || fail "$folder/installed.txt could not be written"; fi
  if entry_is_ours; then rm -f "$entry" || fail "$entry could not be deleted"; fi
  if link_is_ours; then rm -f "$link" || fail "$link could not be deleted"; fi
  delete_by_record "$folder"
  say "Kronidas is uninstalled."
  say "Your settings stay in $settings/kronidas/settings.toml and your session in $session/kronidas/session.json."
  for path in "$folder" "$folder.old" "$folder.new"; do
    case $(state "$path") in
      absent) ;;
      empty) say "$path is empty and stays, because it could not be deleted." ;;
      *) say "$path still has files that this script did not put there." ;;
    esac
  done
}

# The first folder, or the second one when the first is not a full address.
below() {
  case $1 in
    /*) say "${1%/}" ;;
    *) say "$2" ;;
  esac
}

main() {
  export LC_ALL=C
  site=https://github.com/waner11/kronidas
  home=${HOME:-}
  home=${home%/}
  data=$(below "${XDG_DATA_HOME:-}" "$home/.local/share")
  settings=$(below "${XDG_CONFIG_HOME:-}" "$home/.config")
  session=$(below "${XDG_STATE_HOME:-}" "$home/.local/state")
  folder=$data/kronidas
  # Kronidas keeps its settings and its session in a folder of that name in these two.
  case $data in
    "$settings" | "$session") folder=$data/kronidas-program ;;
  esac
  program=$folder/kronidas
  link=$home/.local/bin/kronidas
  entry=$data/applications/kronidas.desktop
  work=
  made=
  swapped=
  uninstalling=
  version=
  trap clean EXIT
  trap 'exit 1' INT TERM HUP
  case $#${1:-} in
    0) install ;;
    1--uninstall)
      uninstalling=yes
      uninstall
      ;;
    *) fail "usage: sh install.sh [--uninstall]" ;;
  esac
}

main "$@"
