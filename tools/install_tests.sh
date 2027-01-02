#!/bin/bash
# Installs, updates and uninstalls Kronidas with install.sh and the packages in FOLDER, in a container of
# IMAGE that is thrown away. With old-glibc it only checks that install.sh refuses that system.
# FOLDER has the packages for Linux x86-64 and aarch64, and the processor of IMAGE says which one is tried.
# usage: tools/install_tests.sh FOLDER IMAGE [old-glibc] (needs Docker)
set -euo pipefail
script=/repo/install.sh
suite=/repo/tools/install_tests.sh
processor=$(uname -m)
# The one folder in the package of this processor, and what belongs to the other processor.
case $processor in
  aarch64) top=kronidas-linux-arm64 other_top=kronidas-linux-x64 other_processor=x86_64 other_ldconfig=x86-64 ;;
  *) top=kronidas-linux-x64 other_top=kronidas-linux-arm64 other_processor=aarch64 other_ldconfig=AArch64 ;;
esac
package=$top.tar.gz

# What the cases use. Each one runs as a process of its own, with a HOME of its own.

fail() { told=yes; echo "FAILED $name: expected $1, got ${2//$'\n'/ | }"; exit 1; }
stopped() {
  kill $(jobs -p) 2> /dev/null || true
  [ "$told" ] || echo "FAILED $name: expected no error, got one from: $1"
}

# Takes the packages from the folder of /made with that name.
from() { export KRONIDAS_INSTALL_FROM; KRONIDAS_INSTALL_FROM=file://$(echo "/made/$1"/v*); }

# Puts a program of that name in front of the one of the system.
front() {
  printf '#!/bin/sh\n%s\n' "$2" > "$HOME/front/$1"
  chmod +x "$HOME/front/$1"
  PATH=$HOME/front:$system_path
}

run() {
  code=0
  # Here nobody presses Enter, which is what ends the line of the question.
  out=$(set +eo pipefail; "$@" 2>&1 | tr -d '\r' | sed 's|Run it now? \[y/N\] |&\n|'; exit "${PIPESTATUS[0]}") || code=$?
  [ -z "$(ls -A "$TMPDIR")" ] || fail "no temporary files" "$(ls -A "$TMPDIR")"
}
piped() { cat "$script" | setsid -w sh; }
piped_uninstall() { cat "$script" | setsid -w sh -s -- --uninstall; }
typed() { printf '%s\n' "$1" | script -qec "cat $script | sh" /dev/null; }
install() { run piped; }
uninstall() { run piped_uninstall; }
answer() { run typed "$1"; }

# The last run ended with that code and wrote each of those lines.
ended() {
  local code_wanted=$1 line
  shift
  [ "$code" = "$code_wanted" ] || fail "code $code_wanted" "code $code: $out"
  for line; do grep -Fxq -- "$line" <<< "$out" || fail "the line '$line'" "$out"; done
}
says() { local text; for text; do [[ $out == *"$text"* ]] || fail "'$text'" "$out"; done; }
silent() { local text; for text; do [[ $out != *"$text"* ]] || fail "no '$text'" "$out"; done; }

picture() {
  find "$HOME" -path "$TMPDIR" -prune -o \( ! -type d -o -name 'kronidas*' \) -printf '%p %y %s %T@ %l\n' | sort
}
unchanged() { [ "$(picture)" = "$before" ] || fail "nothing changed" "$(diff <(echo "$before") <(picture))"; }
gone() { local path; for path; do [ ! -e "$path" ] && [ ! -L "$path" ] || fail "no $path" "$(ls -lad "$path")"; done; }
nothing_installed() { gone "$folder" "$folder.new" "$folder.old" "$link" "$entry"; }
starts() { "$link" --version > /dev/null 2>&1 || fail "that $link starts" "$("$link" --version 2>&1 || true)"; }

# What is installed is the unpacked package in FILES, whole and finished.
installed_from() {
  local files=$1 version=$2 sum=$3 record=$folder/installed.txt wanted
  wanted=$(diff -r -x installed.txt "$files" "$folder" 2>&1) || fail "the files of $files" "$wanted"
  wanted=$(echo "version $version"; echo "sum $sum"; ls -A "$files" | sed 's/^/file /'; echo done)
  [ "$(sort "$record")" = "$(sort <<< "$wanted")" ] && [ "$(tail -n 1 "$record")" = done ] ||
    fail "the record $wanted" "$(cat "$record")"
  [ "$(readlink "$link")" = "$folder/kronidas" ] || fail "the link $link" "$(ls -la "$(dirname "$link")")"
  wanted=$(
    printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Kronidas' \
      'Comment=A light terminal with tabs, groups and split panes' "Exec=\"$folder/kronidas\""
    [ ! -e "$files/kronidas.svg" ] || echo "Icon=$folder/kronidas.svg"
    printf '%s\n' 'Terminal=false' 'Categories=System;TerminalEmulator;' 'StartupWMClass=Kronidas'
  )
  [ "$(cat "$entry")" = "$wanted" ] || fail "the entry $wanted" "$(cat "$entry")"
  gone "$folder.new" "$folder.old"
}
installed() {
  local version
  version=$(basename "/made/$1"/v*)
  installed_from "/made/$1/$top" "${version#v}" "$(sed "s/ .*//;q" "/made/$1/sum")"
}
older() {
  from older
  install
  ended 0 "Kronidas 9.9.8 is installed in $folder."
  installed older
  from new
}

no_apt() {
  [ ! -s /var/log/sudo.log ] || fail "no call of sudo" "$(cat /var/log/sudo.log)"
  [ "$(packages)" = "$(cat /made/packages)" ] || fail "no new package" "$(diff /made/packages <(packages))"
}
packages() { dpkg-query -W -f '${binary:Package}\n' | sort; }

refused='Kronidas was not installed: '
kept='Kronidas was not updated, and the version that was there still works: '
needs='Kronidas needs these to open, and they are missing: '
libraries='libfontconfig.so.1, libfreetype.so.6, libharfbuzz.so.0, libwayland-client.so.0, libxcb-randr.so.0, libxcb.so.1, libxkbcommon.so.0'
rest='libvulkan.so.1, a Vulkan driver, a font with letters of one width'
names='libfontconfig1 libfreetype6 libharfbuzz0b libwayland-client0 libxcb-randr0 libxcb1 libxkbcommon0 libvulkan1 mesa-vulkan-drivers fonts-dejavu-core'
apt_line="sudo apt-get update && sudo apt-get install -y $names"
unknown='libnotknown.so.1 (its package is not known to this script)'
question='Run it now? [y/N] '
move_it='. Move that folder somewhere else and run the same line again'
not_ours() { echo "$1 is not from this script. Move it somewhere else and run the same line again"; }

# The cases that start without the packages that Kronidas needs.

published() {
  curl -fsSL --retry 3 -o /dev/null "https://github.com/waner11/kronidas/releases/tag/v$1" ||
    fail "the version of a release" "$1"
}
case_no_terminal() {
  unset KRONIDAS_INSTALL_FROM
  local site=https://github.com/waner11/kronidas/releases/latest/download version
  curl -fsSL --retry 3 -o "$HOME/sums" "$site/SHA256SUMS.txt"
  install
  # Releases up to 0.2.0 have no package for aarch64, and there the installer has to say so.
  if [ "$processor" = aarch64 ] && ! grep -q "$package\$" "$HOME/sums"; then
    version=$(sed -n "s/^${refused}Kronidas \(.*\) has no package for .*/\1/p" <<< "$out")
    ended 1 "${refused}Kronidas $version has no package for Linux aarch64"
    published "$version"
    nothing_installed
    no_apt
    return
  fi
  # The published release can need other libraries than the package that the rest of the cases try.
  ended 0
  says "$needs" 'sudo apt-get update && sudo apt-get install -y '
  silent "$question" 'Taking the packages'
  no_apt
  curl -fsSL --retry 3 -o "$HOME/$package" "$site/$package"
  tar -xzf "$HOME/$package" -C "$HOME"
  version=$(sed -n 's/^Kronidas \(.*\) is installed in .*/\1/p' <<< "$out")
  published "$version"
  installed_from "$HOME/$top" "$version" "$(sha256sum < "$HOME/$package" | sed 's/ .*//')"
}
case_says_no() {
  from older
  answer ''
  ended 0 "$needs$libraries, $rest" "$apt_line"
  says "$question"
  installed older
  from new
  answer n
  ended 0 "$needs$libraries, $rest" "$apt_line" "Kronidas 9.9.9 is installed in $folder."
  says "$question"
  [ "$(tail -n 2 <<< "$out")" = "$needs$libraries, $rest"$'\n'"$apt_line" ] || fail "both lines again at the end" "$out"
  installed new
  no_apt
}
case_no_sudo() {
  mkdir "$HOME/usr"
  ln -s /usr/bin/* "$HOME/usr"
  rm "$HOME/usr/sudo"
  PATH=$HOME/usr
  answer y
  ended 0 "$needs$libraries, $rest" "$apt_line"
  silent "$question"
  installed new
  no_apt
}
case_root() {
  answer n
  ended 0 "$needs$libraries, $rest" "apt-get update && apt-get install -y $names"
  says "$question"
  silent sudo
  installed new
  no_apt
}
case_again_missing() {
  install
  installed new
  before=$(picture)
  answer y
  ended 0 "Kronidas 9.9.9 is already installed in $folder. Nothing changed." "$needs$libraries, $rest" "$apt_line"
  silent "$question"
  unchanged
  no_apt
}
case_apt_fails() {
  local yes
  front sudo 'echo "$*" >> "$HOME/calls"; exit 1'
  for yes in yes Yes YES Y; do
    rm -f "$HOME/calls"
    answer "$yes"
    ended 1 "$apt_line" \
      "${refused}the packages did not install. Run the line above by hand, then this one again"
    [ "$(cat "$HOME/calls")" = 'apt-get update' ] || fail "one call of sudo" "$(cat "$HOME/calls")"
    nothing_installed
  done
}
case_still_missing() {
  front sudo 'echo "$*" >> "$HOME/calls"'
  answer y
  ended 1 "${refused}these are still missing: $libraries, $rest"
  [ "$(cat "$HOME/calls")" = $'apt-get update\napt-get install -y '"$names" ] ||
    fail "two calls of sudo" "$(cat "$HOME/calls")"
  nothing_installed
}
case_other_linux() {
  answer y
  ended 0 "$needs$libraries, $rest"
  silent "$question" apt-get 'Ubuntu and Debian'
  installed new
  no_apt
}
case_like_ubuntu() {
  answer n
  ended 0 "$needs$libraries, $rest" "$apt_line" 'Ubuntu and Debian do it by themselves the next time you sign in.'
  says "$question"
  installed new
  no_apt
}

# The two that install them.

apt_ran() {
  local calls
  calls=$(sed -n 's/.*COMMAND=//p' /var/log/sudo.log)
  [ "$calls" = $'/usr/bin/apt-get update\n/usr/bin/apt-get install -y '"$names" ] ||
    fail "the two calls of sudo" "$calls"
}
case_mixed() {
  from unknown
  answer y
  ended 0 "$needs$(sed 's/, libwayland/, libnotknown.so.1 (its package is not known to this script), libwayland/' <<< "$libraries"), $rest" \
    "$apt_line" "$needs$unknown"
  says "$question"
  apt_ran
  installed unknown
}
case_says_yes() {
  answer y
  ended 0 "$apt_line" "Kronidas 9.9.9 is installed in $folder."
  says "$question"
  [ "$(grep -Fc "$needs" <<< "$out")" = 1 ] || fail "that nothing is missing after it" "$out"
  apt_ran
  installed new
  env -i HOME="$HOME" bash -lc 'kronidas --version' > "$HOME/version" 2>&1 ||
    fail "kronidas by name in a new console" "$(cat "$HOME/version")"
}

# The cases with the packages in place.

screen() {
  unset WAYLAND_DISPLAY
  Xvfb -displayfd 3 -screen 0 1280x860x24 3> "$HOME/display" 2> /dev/null &
  for _ in $(seq 100); do [ -s "$HOME/display" ] && break; sleep 0.1; done
  export DISPLAY=:$(cat "$HOME/display") KRONIDAS_SHELL=/bin/bash
  openbox 2> /dev/null &
  sleep 1
}
window() {
  timeout 30 xdotool search --sync --onlyvisible --name Kronidas | head -n 1 || fail "a window of Kronidas" "none"
}
# A busy computer can lose the keys, so it presses them again while the window is there.
close() {
  for _ in $(seq 10); do
    xdotool key alt+F4
    for _ in $(seq 20); do xprop -id "$1" WM_CLASS > /dev/null 2>&1 || return 0; sleep 0.1; done
  done
  fail "that it closes" "an open window"
}
case_open() {
  install
  installed new
  wanted=$(desktop-file-validate "$entry" 2>&1) || fail "a valid entry" "$wanted"
  screen
  gio launch "$entry" > "$HOME/log" 2>&1 || fail "that the entry opens" "$(cat "$HOME/log")"
  local id
  id=$(window)
  [[ $(xprop -id "$id" WM_CLASS) == *'"Kronidas"'* ]] || fail "the class Kronidas" "$(xprop -id "$id" WM_CLASS)"
  sleep 2
  close "$id"
  wanted=$(bash /repo/tools/smoke.sh "$link" 2>&1) && [[ $wanted == *ok:* ]] ||
    fail "ok: of tools/smoke.sh" "$wanted"
}
case_update() {
  older
  screen
  "$link" "$HOME" 2> "$HOME/log" &
  local kronidas=$! id
  id=$(window)
  sleep 2
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
  xdotool type --delay 20 "echo typed > done.txt"
  xdotool key Return
  for _ in $(seq 100); do [ -s "$HOME/done.txt" ] && break; sleep 0.1; done
  [ -s "$HOME/done.txt" ] || fail "that the open Kronidas goes on" "$(cat "$HOME/log")"
  close "$id"
  wait $kronidas || fail "code 0 of the open Kronidas" "$?"
}
case_unknown_library() {
  from unknown
  answer y
  ended 0 "$needs$unknown" "Kronidas 9.9.9 is installed in $folder."
  silent apt-get "$question"
  installed unknown
}
case_other_vulkan() {
  front ldconfig "echo 'libvulkan.so.1 (libc6,$other_ldconfig) => /lib/libvulkan.so.1'"
  install
  ended 0 "${needs}libvulkan.so.1" 'sudo apt-get update && sudo apt-get install -y libvulkan1'
  installed new
}
case_again() {
  install
  installed new
  before=$(picture)
  install
  ended 0 "Kronidas 9.9.9 is already installed in $folder. Nothing changed."
  silent "$needs"
  unchanged
}
case_again_gone() {
  local file
  install
  installed new
  for file in LICENSE kronidas; do
    rm "$folder/$file"
    install
    ended 0 "Kronidas 9.9.9 is installed in $folder."
    installed new
  done
  rm "$folder/kronidas"
  from sum
  install
  ended 1 "${refused}the sum of $package is not the one in SHA256SUMS.txt"
}
case_icon() {
  from no-icon
  install
  installed no-icon
  from new
  install
  installed new
  [ -s "$folder/kronidas.svg" ] || fail "$folder/kronidas.svg" "none"
}

# A package that is refused, over an older version that stays whole.
refuses() {
  older
  from "$1"
  before=$(picture)
  install
  [ "$code" = 1 ] || fail "code 1" "code $code: $out"
  says "$kept$2"
  unchanged
  starts
}
case_sum() {
  from sum
  install
  ended 1 "${refused}the sum of $package is not the one in SHA256SUMS.txt"
  nothing_installed
  refuses sum "the sum of $package is not the one in SHA256SUMS.txt"
}
case_no_sum() {
  local sums=/made/no-sum/v9.9.9/SHA256SUMS.txt why="Kronidas 9.9.9 has no package for Linux $processor"
  grep -q " $other_top.tar.gz\$" "$sums" || fail "the line of the other package" "$(cat "$sums")"
  from no-sum
  install
  ended 1 "$refused$why"
  nothing_installed
  refuses no-sum "$why"
}
case_bad_sum() {
  refuses bad-sum "SHA256SUMS.txt does not have one sum for $package"
  from two-bad-sums
  install
  ended 1 "${kept}SHA256SUMS.txt does not have one sum for $package"
  unchanged
}
case_spare_line() {
  from spare-line
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
}
case_two_sums() { refuses two-sums "SHA256SUMS.txt does not have one sum for $package"; }
case_no_package() { refuses no-package "file:///made/no-package/v9.9.9/$package did not download ("; }
case_broken_tar() { refuses broken-tar "$package did not unpack ("; }
case_no_program() {
  from text-program
  install
  ended 1
  says "${refused}ldd cannot read the program ("
  nothing_installed
  refuses no-program "$package did not unpack ("
}
case_full_disk() {
  export XDG_DATA_HOME=/small
  folder=/small/kronidas entry=/small/applications/kronidas.desktop
  older
  install
  [ "$code" != 0 ] || fail "a code that is not 0" "code 0: $out"
  says "$kept$package did not unpack ("
  [[ $out == *'No space left'* || $out == *'Wrote only'* ]] || fail "that the disk is full" "$out"
  installed older
  starts
}

foreign() {
  before=$(picture)
  install
  ended 1 "$1$(not_ours "$2")"
  unchanged
}
case_foreign_folder() {
  mkdir -p "$folder"
  echo mine > "$folder/mine.txt"
  foreign "$refused" "$folder"
}
case_foreign_file() {
  older
  echo mine > "$folder/mine.txt"
  foreign "$kept" "$folder/mine.txt"
}
case_foreign_link() {
  mkdir -p "$HOME/.local/bin"
  ln -s /bin/true "$link"
  foreign "$refused" "$link"
  rm "$link"
  echo mine > "$link"
  foreign "$refused" "$link"
}
case_foreign_entry() {
  mkdir -p "$(dirname "$entry")"
  printf '[Desktop Entry]\nExec="%s" --other\n' "$folder/kronidas" > "$entry"
  foreign "$refused" "$entry"
}

half_done() {
  mkdir "$folder.new"
  printf 'version 9.9.9\nsum 0\n' > "$folder.new/installed.txt"
  echo half > "$folder.new/kronidas"
}
case_leftovers_new() {
  older
  half_done
  install
  ended 0
  installed new
  from older
  mkdir "$folder.new"
  install
  ended 0
  installed older
  half_done
  : > "$folder.new/installed.txt"
  from new
  install
  ended 0
  installed new
}
case_leftovers_new_foreign() {
  older
  mkdir "$folder.new"
  echo mine > "$folder.new/mine.txt"
  foreign "$kept" "$folder.new"
  uninstall
  ended 0 'Kronidas is uninstalled.' "$folder.new still has files that this script did not put there."
  gone "$folder" "$link" "$entry"
  [ "$(cat "$folder.new/mine.txt")" = mine ] || fail "that $folder.new stays" "$(ls -A "$folder.new")"
}
case_leftovers_old_empty() {
  older
  mkdir "$folder.old"
  install
  ended 0
  installed new
}
case_leftovers_old_foreign() {
  older
  mkdir "$folder.old"
  echo mine > "$folder.old/mine.txt"
  foreign "$kept" "$folder.old"
  uninstall
  ended 0 'Kronidas is uninstalled.' "$folder.old still has files that this script did not put there."
  gone "$folder" "$link" "$entry"
  [ "$(cat "$folder.old/mine.txt")" = mine ] || fail "that $folder.old stays" "$(ls -A "$folder.old")"
}
case_leftovers_back() {
  older
  mv "$folder" "$folder.old"
  from sum
  install
  ended 1 "${kept}the sum of $package is not the one in SHA256SUMS.txt"
  installed older
  starts
  mv "$folder" "$folder.old"
  mkdir "$folder"
  install
  ended 1 "${kept}the sum of $package is not the one in SHA256SUMS.txt"
  installed older
  mv "$folder" "$folder.old"
  from new
  install
  ended 0
  installed new
}
case_leftovers_old() {
  older
  cp -a "$folder" "$folder.old"
  from sum
  install
  ended 1
  installed older
  cp -a "$folder" "$folder.old"
  echo mine > "$folder.old/mine.txt"
  foreign "$kept" "$folder.old/mine.txt"
}
case_leftovers_old_bad_record() {
  older
  cp -a "$folder" "$folder.old"
  : > "$folder/installed.txt"
  before=$(picture)
  install
  ended 1 "$refused$folder/installed.txt cannot be read: it has no version or no sum$move_it"
  unchanged
  uninstall
  ended 1 "Kronidas was not uninstalled: $folder/installed.txt cannot be read: it has no version or no sum"
  unchanged
}
case_leftovers_undone() {
  install
  installed new
  sed -i '$d' "$folder/installed.txt"
  rm "$link" "$entry"
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
}
case_leftovers_uninstall() {
  older
  mv "$folder" "$folder.old"
  half_done
  uninstall
  ended 0 'Kronidas is uninstalled.'
  nothing_installed
  older
  cp -a "$folder" "$folder.old"
  echo mine > "$folder.old/mine.txt"
  uninstall
  ended 0 'Kronidas is uninstalled.' "$folder.old still has files that this script did not put there."
  gone "$folder" "$link" "$entry"
  [ "$(ls -A "$folder.old")" = mine.txt ] || fail "only the file of the person" "$(ls -A "$folder.old")"
}
case_leftovers_swap() {
  older
  local part
  for part in new old; do
    front mv "case \"\$*\" in *kronidas.$part*) exit 1;; esac; exec /usr/bin/mv \"\$@\""
    before=$(picture)
    install
    ended 1 "${kept}something is using $folder. Close Kronidas and any console that is in that folder"
    unchanged
    starts
  done
  PATH=$system_path
  install
  ended 0
  installed new
}
case_leftovers_unfinished() {
  older
  rm -r "$HOME/.local/bin"
  echo mine > "$HOME/.local/bin"
  install
  [ "$code" = 1 ] || fail "code 1" "code $code: $out"
  says "Kronidas 9.9.9 is in $folder but not finished (" '). Run the same line again.'
  rm "$HOME/.local/bin"
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
}
# Stops the installer with SIGNAL while it unpacks.
stop() {
  older
  before=$(picture)
  from big
  # Without job control, a program that is started with & ignores the signal of Ctrl+C.
  set -m
  cat "$script" | sh > "$HOME/log" 2>&1 &
  set +m
  for _ in $(seq 3000); do [ -e "$folder.new/kronidas" ] && break; sleep 0.01; done
  [ -e "$folder.new/kronidas" ] || fail "that it unpacks" "$(cat "$HOME/log")"
  kill "-$1" -- "-$(jobs -p | head -n 1)"
  code=0
  wait $! || code=$?
}
case_stopped_kill() {
  stop KILL
  [ "$code" = 137 ] || fail "code 137" "code $code"
  [ -e "$folder.new/installed.txt" ] || fail "a record in $folder.new" "$(ls -A "$folder.new")"
  starts
  rm -rf "${TMPDIR:?}"/*
  install
  ended 0
  installed big
}
case_stopped_int() {
  stop INT
  [ "$code" = 1 ] || fail "code 1" "code $code"
  [ -z "$(ls -A "$TMPDIR")" ] || fail "no temporary files" "$(ls -A "$TMPDIR")"
  rm "$HOME/log"
  unchanged
  starts
  install
  ended 0
  installed big
}
case_bad_record() {
  older
  echo mine > "$folder/../x"
  local line record=$folder/installed.txt
  cp "$record" "$HOME/record"
  for line in 'file ../x' 'file a/b' 'file ..' 'file ' 'path added' 'sum 12' 'more'; do
    (head -n 2 "$HOME/record"; echo "$line"; tail -n +3 "$HOME/record") > "$record"
    before=$(picture)
    uninstall
    ended 1 "Kronidas was not uninstalled: $record cannot be read: $line"
    unchanged
    install
    ended 1 "$kept$record cannot be read: $line$move_it"
    unchanged
  done
  for line in '' version sum; do
    grep -v "^$line" "$HOME/record" > "$record" || true
    before=$(picture)
    uninstall
    ended 1 "Kronidas was not uninstalled: $record cannot be read: it has no version or no sum"
    unchanged
    install
    [ "$code" = 1 ] || fail "code 1" "code $code: $out"
    says "$record cannot be read: it has no version or no sum$move_it"
    unchanged
  done
}
case_no_release() {
  export KRONIDAS_INSTALL_FROM=file:///made/nothing/v9.9.9
  install
  [ "$code" = 1 ] || fail "code 1" "code $code: $out"
  says "${refused}$KRONIDAS_INSTALL_FROM/SHA256SUMS.txt did not download ("
  nothing_installed
  unset KRONIDAS_INSTALL_FROM
  front curl 'printf https://github.com/waner11/kronidas/releases'
  install
  ended 1 "${refused}GitHub shows no published release"
  nothing_installed
}

case_system() {
  local more='There is one for Windows x64, one for Linux x86-64 and one for Linux aarch64'
  front uname 'case $1 in -s) echo Darwin;; *) echo x86_64;; esac'
  install
  ended 1 "${refused}there is no package for Darwin x86_64. $more"
  front uname 'case $1 in -s) echo Linux;; *) echo armv7l;; esac'
  install
  ended 1 "${refused}there is no package for Linux armv7l. $more"
  rm "$HOME/front/uname"
  front getconf 'exit 1'
  install
  ended 1 "${refused}this system does not use glibc, and the package needs it"
  nothing_installed
}
case_other_processor() {
  front uname "case \$1 in -s) echo Linux;; *) echo $other_processor;; esac"
  install
  ended 1
  says "${refused}ldd cannot read the program ("
  nothing_installed
}
# Linux lists what an ARM processor can do in /proc/cpuinfo, and here that list is the one given.
arm_processor() {
  printf 'processor\t: 0\n%b\nCPU part\t: 0xd08\n' "$1" > "$HOME/cpuinfo"
  front uname 'case $1 in -s) echo Linux;; *) echo aarch64;; esac'
  front sed "case \"\$*\" in *' /proc/cpuinfo') exec $real_sed -n \"\$2\" '$HOME/cpuinfo';; *) exec $real_sed \"\$@\";; esac"
}
case_old_arm() {
  local real_sed features why='this processor is too old for the package, which needs one like that of a Raspberry Pi 5 or an AWS Graviton2, or newer'
  real_sed=$(command -v sed)
  # A Raspberry Pi 4, and processors with only one of the two that the program uses.
  for features in 'fp asimd evtstrm crc32 cpuid' 'fp asimd crc32 atomics cpuid asimdrdm' 'fp asimd crc32 cpuid asimddp'; do
    arm_processor "Features\t: $features"
    install
    ended 1 "$refused$why"
    silent "$needs"
    nothing_installed
  done
  # A Raspberry Pi 5, and a system that does not list them.
  for features in 'Features\t: fp asimd aes crc32 atomics fphp asimdhp asimdrdm lrcpc asimddp' 'BogoMIPS\t: 108.00'; do
    arm_processor "$features"
    install
    if [ "$processor" = aarch64 ]; then
      ended 0 "Kronidas 9.9.9 is installed in $folder."
      uninstall
      nothing_installed
    else
      ended 1
      says "${refused}ldd cannot read the program ("
    fi
  done
}
case_tool() {
  local tool
  mkdir "$HOME/usr"
  ln -s /usr/bin/* "$HOME/usr"
  for tool in curl tar gzip sha256sum ldd; do
    rm "$HOME/usr/$tool"
    PATH=$HOME/usr
    install
    ended 1 "${refused}it needs $tool, which is not here"
    ln -s "/usr/bin/$tool" "$HOME/usr"
  done
  nothing_installed
}
case_folders() {
  local usual=$HOME
  export XDG_DATA_HOME=relative
  mkdir -p "$folder"
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
  XDG_DATA_HOME="$HOME/a\$b"
  install
  ended 1
  says "$refused$XDG_DATA_HOME/kronidas has "
  gone "$XDG_DATA_HOME"
  unset XDG_DATA_HOME
  HOME=relative
  install
  HOME=$usual
  ended 1
  says "${refused}HOME "
}
# Kronidas keeps its own files in a folder "kronidas" too, below the ones of the settings and the session.
case_shared_folder() {
  local way mine
  for way in state config usual; do
    export XDG_DATA_HOME=$HOME/$way
    unset XDG_STATE_HOME XDG_CONFIG_HOME
    case $way in
      state) export XDG_STATE_HOME=$XDG_DATA_HOME/ ;;
      config) export XDG_CONFIG_HOME=$XDG_DATA_HOME ;;
      usual) XDG_DATA_HOME=$HOME/.local/state ;;
    esac
    mine=$XDG_DATA_HOME/kronidas
    folder=$XDG_DATA_HOME/kronidas-program entry=$XDG_DATA_HOME/applications/kronidas.desktop
    mkdir -p "$mine/shell"
    echo mine > "$mine/session.json"
    echo mine > "$mine/settings.toml"
    older
    install
    ended 0 "Kronidas 9.9.9 is installed in $folder."
    installed new
    starts
    uninstall
    ended 0 'Kronidas is uninstalled.'
    silent 'still has files'
    nothing_installed
    [ "$(ls "$mine")" = $'session.json\nsettings.toml\nshell' ] || fail "the files of the person" "$(ls "$mine")"
  done
}
case_usage() {
  run sh -c "cat $script | sh -s -- --other"
  ended 1
  says usage: --uninstall
  nothing_installed
}
case_root_by_sudo() {
  run sh -c "cat $script | sudo sh"
  ended 1 "${refused}run it without sudo"
  sudo test ! -e /root/.local || fail "nothing in the folder of root" "/root/.local"
  nothing_installed
}
case_spaces() {
  [[ $HOME == *' '* ]] || fail "a HOME with a space" "$HOME"
  install
  ended 0 "Kronidas 9.9.9 is installed in $folder."
  installed new
  env -i HOME="$HOME" bash -lc 'kronidas --version' > "$HOME/version" 2>&1 ||
    fail "kronidas by name in a new console" "$(cat "$HOME/version")"
  uninstall
  ended 0 'Kronidas is uninstalled.'
  nothing_installed
}
case_path_advice() {
  local file
  install
  ended 0 '~/.local/bin is not in your PATH. Add this to the start-up file of your shell: export PATH="$HOME/.local/bin:$PATH"' \
    'Ubuntu and Debian do it by themselves the next time you sign in.' \
    'Start it from the menu of applications, or with kronidas in a new console.' \
    "It added the link $link and the entry $entry."
  for file in $(ls -A /etc/skel); do
    cmp "/etc/skel/$file" "$HOME/$file" || fail "the same $file" "another"
  done
  # fc-list makes .cache.
  [ "$(ls -A "$HOME" | grep '^\.' | grep -Fvx -e .cache -e .local)" = "$(ls -A /etc/skel)" ] ||
    fail "no start-up file more" "$(ls -A "$HOME")"
  from older
  PATH=$HOME/.local/bin:$PATH
  install
  ended 0
  silent 'is not in your PATH' 'Ubuntu and Debian'
}

person() {
  mkdir -p "$1/kronidas" "$2/kronidas"
  echo settings > "$1/kronidas/settings.toml"
  echo session > "$2/kronidas/session.json"
  stays="Your settings stay in $1/kronidas/settings.toml and your session in $2/kronidas/session.json."
}
case_uninstall() {
  local tool
  person "$HOME/.config" "$HOME/.local/state"
  install
  installed new
  for tool in curl ldd uname getconf ldconfig; do front "$tool" 'echo "$0" >> "$HOME/calls"; exit 1'; done
  uninstall
  ended 0 'Kronidas is uninstalled.' "$stays"
  silent 'still has files'
  nothing_installed
  gone "$HOME/calls"
  [ "$(cat "$HOME/.config/kronidas/settings.toml" "$HOME/.local/state/kronidas/session.json")" = $'settings\nsession' ] ||
    fail "the settings and the session" "$(find "$HOME/.config" "$HOME/.local/state")"

  PATH=$system_path
  install
  sed -i '$d' "$folder/installed.txt"
  rm "$folder/LICENSE"
  export XDG_CONFIG_HOME=$HOME/c XDG_STATE_HOME=$HOME/s
  person "$HOME/c" "$HOME/s"
  uninstall
  ended 0 'Kronidas is uninstalled.' "$stays"
  nothing_installed

  install
  chmod 555 "$(dirname "$folder")"
  uninstall
  chmod 755 "$(dirname "$folder")"
  ended 0 'Kronidas is uninstalled.' "$folder is empty and stays, because it could not be deleted."
  silent 'still has files'
  rmdir "$folder" || fail "an empty $folder" "$(ls -A "$folder")"
  nothing_installed
}
case_uninstall_foreign() {
  install
  echo mine > "$folder/mine.txt"
  ln -sf /bin/true "$link"
  sed -i 's/^Exec=.*/Exec=other/' "$entry"
  uninstall
  ended 0 'Kronidas is uninstalled.' "$folder still has files that this script did not put there."
  [ "$(ls -A "$folder")" = mine.txt ] || fail "only the file of the person" "$(ls -A "$folder")"
  [ "$(readlink "$link")" = /bin/true ] || fail "the other link" "$(ls -la "$HOME/.local/bin")"
  grep -Fxq Exec=other "$entry" || fail "the other entry" "$(ls "$(dirname "$entry")")"
}
case_uninstall_none() {
  before=$(picture)
  uninstall
  ended 0 'This script has not installed Kronidas here. Nothing changed.'
  unchanged
  mkdir -p "$folder"
  echo mine > "$folder/mine.txt"
  before=$(picture)
  uninstall
  ended 0 'This script has not installed Kronidas here. Nothing changed.'
  unchanged
}
case_cut() {
  local size part
  size=$(wc -c < "$script")
  for part in 1 2 3 4 5 6 7; do
    head -c $((size * part / 8)) "$script" > "$HOME/cut"
    setsid -w sh < "$HOME/cut" > /dev/null 2>&1 || true
    nothing_installed
  done
}
case_old_glibc() {
  local there needed
  there=$(getconf GNU_LIBC_VERSION)
  needed=$(cat "/made/new/$top"/* | grep -aoE 'GLIBC_[0-9.]+' | sort -Vu | tail -n 1)
  answer y
  ended 1 "${refused}this system has glibc ${there#glibc } and Kronidas needs ${needed#GLIBC_}"
  echo "$out"
  silent "$question" "$needs"
  nothing_installed
  no_apt
}

run_case() {
  name=$1
  system_path=/usr/local/bin:/usr/bin:/bin
  export HOME="/tries/$name of $(id -un)" PATH=$system_path
  export TMPDIR=$HOME/tmp
  folder=$HOME/.local/share/kronidas link=$HOME/.local/bin/kronidas
  entry=$HOME/.local/share/applications/kronidas.desktop
  mkdir -p "$TMPDIR" "$HOME/front"
  cp -r /etc/skel/. "$HOME"
  cd "$HOME"
  from new
  told=
  trap 'stopped "$BASH_COMMAND"' EXIT
  "case_${name//-/_}"
  told=yes
  echo "ok $name"
}

# What prepares the container. It runs as root.

as_ana() { su - ana -c "bash $suite --case $1"; }
as_root() { bash "$suite" --case "$1"; }

# Runs the cases side by side, each with the function in $how.
how=as_ana
cases() {
  local name
  for name; do
    while [ "$(jobs -rp | wc -l)" -ge 8 ]; do wait -n || true; done
    $how "$name" < /dev/null > "/made/results/$name" 2> "/made/results/$name.errors" &
  done
  wait
  for name; do
    grep -E '^(ok|FAILED) ' "/made/results/$name" | tail -n 1 | grep . ||
      echo "FAILED $name: expected an end, got $(tail -n 3 "/made/results/$name.errors" | tr '\n' ' ')"
  done | tee -a /made/results/all
}
finish() {
  local good all
  good=$(grep -c '^ok ' /made/results/all || true)
  all=$(wc -l < /made/results/all)
  echo "RESULT $good of $all"
  [ "$good" = "$all" ] || exit 1
  exit 0
}

# Packs the folder of the program in /made/NAME as the version VERSION.
pack() {
  mkdir "/made/$1/$2"
  tar --sort=name -I 'gzip -1' -cf "/made/$1/$2/$package" -C "/made/$1" "$top"
  (cd "/made/$1/$2" && sha256sum "$package" > SHA256SUMS.txt)
  cp "/made/$1/$2/SHA256SUMS.txt" "/made/$1/sum"
}
make_packages() {
  local changed
  mkdir -p /made/new/v9.9.9 /made/results
  cp "$1"/* /made/new/v9.9.9
  tar -xzf "/made/new/v9.9.9/$package" -C /made/new --no-same-owner
  grep -F "$package" /made/new/v9.9.9/SHA256SUMS.txt > /made/new/sum
  for changed in older no-icon no-program text-program unknown big; do
    mkdir "/made/$changed"
    cp -r "/made/new/$top" "/made/$changed"
  done
  rm -f "/made/older/$top/kronidas.svg" "/made/no-icon/$top/kronidas.svg" "/made/no-program/$top/kronidas"
  printf '#!/bin/sh\n' > "/made/text-program/$top/kronidas"
  echo older > "/made/older/$top/older.txt"
  patchelf --add-needed libnotknown.so.1 "/made/unknown/$top/kronidas"
  head -c 400M /dev/zero > "/made/big/$top/zeros"
  pack older v9.9.8
  for changed in no-icon no-program text-program unknown big; do pack "$changed" v9.9.9 & done
  wait
  for changed in sum no-sum bad-sum two-bad-sums spare-line two-sums no-package broken-tar; do
    mkdir "/made/$changed"
    cp -r /made/new/v9.9.9 "/made/$changed"
  done
  cp "/made/no-icon/v9.9.9/$package" /made/sum/v9.9.9
  sed -i "/$package/d" /made/no-sum/v9.9.9/SHA256SUMS.txt
  # Without its first digit a sum has 63.
  sed -i "/$package/s/^.//" /made/bad-sum/v9.9.9/SHA256SUMS.txt /made/two-bad-sums/v9.9.9/SHA256SUMS.txt
  sed 's/^.//' /made/older/sum | tee -a /made/two-bad-sums/v9.9.9/SHA256SUMS.txt >> /made/spare-line/v9.9.9/SHA256SUMS.txt
  cat /made/older/sum >> /made/two-sums/v9.9.9/SHA256SUMS.txt
  rm "/made/no-package/v9.9.9/$package"
  truncate -s 2M "/made/broken-tar/v9.9.9/$package"
  (cd /made/broken-tar/v9.9.9 && sha256sum "$package" > SHA256SUMS.txt)
}

add() {
  { apt-get -qq update && apt-get -qq install -y --no-install-recommends "$@"; } > /tmp/apt.log 2>&1 ||
    { cat /tmp/apt.log; exit 1; }
}

inside() {
  export DEBIAN_FRONTEND=noninteractive
  # Debian's images throw away each package they download, and two cases install the same ones.
  rm -f /etc/apt/apt.conf.d/docker-clean
  echo 'Acquire::Retries "3";' > /etc/apt/apt.conf.d/retries
  add curl ca-certificates sudo patchelf
  rm -rf /var/lib/apt/lists/*
  useradd -m -s /bin/bash ana
  printf '%s\n' 'ana ALL=(ALL) NOPASSWD: ALL' 'Defaults logfile=/var/log/sudo.log, loglinelen=0' > /etc/sudoers.d/ana
  touch /var/log/sudo.log
  chmod 644 /var/log/sudo.log
  mkdir -m 1777 /tries /tmp/.X11-unix
  make_packages "$1"
  packages > /made/packages

  if [ "${2:-}" = old-glibc ]; then
    cases old-glibc
    grep '^Kronidas was' /made/results/old-glibc || true
    finish
  fi

  cases no-terminal says-no no-sudo again-missing apt-fails still-missing
  how=as_root
  cases root
  how=as_ana
  cp /etc/os-release /made/os-release
  rm /etc/os-release
  printf 'ID=fedora\nPRETTY_NAME="Fedora Linux"\n' > /etc/os-release
  cases other-linux
  printf 'ID=linuxmint\nID_LIKE="ubuntu debian"\n' > /etc/os-release
  cases like-ubuntu
  cp /made/os-release /etc/os-release

  cases mixed
  packages | comm -13 /made/packages - | xargs -r apt-get -qq purge -y > /dev/null 2>&1
  rm -rf /var/lib/apt/lists/*
  : > /var/log/sudo.log
  cases says-yes

  add xvfb openbox xdotool x11-utils libglib2.0-bin desktop-file-utils
  cases open update stopped-kill stopped-int unknown-library other-vulkan again again-gone icon sum no-sum \
    bad-sum spare-line two-sums no-package broken-tar no-program full-disk foreign-folder foreign-file \
    foreign-link foreign-entry leftovers-new leftovers-new-foreign leftovers-old-empty leftovers-old-foreign \
    leftovers-back leftovers-old leftovers-old-bad-record leftovers-undone leftovers-unfinished \
    leftovers-uninstall leftovers-swap bad-record no-release system other-processor old-arm tool folders shared-folder \
    usage root-by-sudo spaces path-advice uninstall uninstall-foreign uninstall-none cut
  finish
}

outside() {
  [ $# -ge 2 ] || {
    echo "usage: tools/install_tests.sh FOLDER IMAGE [old-glibc], with the packages of both processors in FOLDER"
    exit 1
  }
  docker info > /dev/null 2>&1 || { echo "FAILED: it needs Docker, which does not answer"; exit 1; }
  local repo folder
  repo=$(realpath "$(dirname "$0")/..")
  folder=$(realpath "$1")
  if command -v cygpath > /dev/null; then
    export MSYS_NO_PATHCONV=1
    repo=$(cygpath -m "$repo")
    folder=$(cygpath -m "$folder")
  fi
  exec docker run --rm --init -v "$repo:/repo:ro" -v "$folder:/packages:ro" \
    --tmpfs /small:size=20m,exec,mode=1777 "$2" bash "$suite" --inside /packages "${3:-}"
}

case ${1:-} in
  --inside | --case)
    [ -e /.dockerenv ] || { echo "FAILED: $1 is only for the containers that this script starts"; exit 1; }
    if [ "$1" = --case ]; then run_case "$2"; else inside "$2" "${3:-}"; fi
    ;;
  *) outside "$@" ;;
esac
