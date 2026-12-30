#!/bin/bash
# Opens Kronidas on a screen of its own, types a command into it and closes it.
# usage: tools/smoke.sh PROGRAM (needs Xvfb, openbox and xdotool)
set -euo pipefail
program=$(realpath "$1")
work=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$work"' EXIT
unset WAYLAND_DISPLAY
export XDG_CONFIG_HOME=$work/config XDG_STATE_HOME=$work/state KRONIDAS_SHELL=/bin/bash

Xvfb -displayfd 3 -screen 0 1280x860x24 3> "$work/display" 2> /dev/null &
for _ in $(seq 100); do [ -s "$work/display" ] && break; sleep 0.1; done
export DISPLAY=:$(cat "$work/display")
openbox 2> /dev/null &
sleep 1

"$program" "$work" 2> "$work/log" &
kronidas=$!
fail() { echo "FAILED: $1"; cat "$work/log"; exit 1; }
timeout 30 xdotool search --sync --onlyvisible --name Kronidas > /dev/null || fail "no window"
sleep 2
xdotool type --delay 20 "echo typed > done.txt"
xdotool key Return
for _ in $(seq 100); do [ -s "$work/done.txt" ] && break; sleep 0.1; done
[ -s "$work/done.txt" ] || fail "the shell did not get the command"
xdotool key alt+F4
for _ in $(seq 100); do kill -0 $kronidas 2> /dev/null || break; sleep 0.1; done
kill -0 $kronidas 2> /dev/null && fail "it did not close"
wait $kronidas || fail "it ended with code $?"
echo "ok: the window opened, ran a command and closed"
