#!/usr/bin/env bash
# Replaces the real commands with stand-ins, so nothing on this computer changes.
script="$(cd "$(dirname "$0")/.." && pwd)/scripts/system-commands.sh"
box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
bad=0; check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (got $2)"; bad=$((bad+1)); fi; }
for c in brew apt-get dnf paccache journalctl flatpak; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit ${FAKE:-0}\n' "$c" "$box" > "$box/$c"; chmod +x "$box/$c"; done
fakeid() { printf '#!/bin/sh\necho %s\n' "$1" > "$box/id"; chmod +x "$box/id"; }
export PATH="$box:$PATH"
run() { bash "$script" "$@" > "$box/out" 2>&1; code=$?; }
fakeid 1000
run list; check 'list works' "$code" 0; check 'list finds apt' "$(grep -c 'supported  apt ' "$box/out")" 1
for n in rm 'apt; whoami' '' '*'; do run run "$n" --execute; check "refuses '$n'" "$code" 2; done
run run apt --force; check 'refuses unknown options' "$code" 2
for n in homebrew apt dnf pacman logs flatpak; do run run "$n"; check "previews $n" "$code" 0; done
for n in apt dnf pacman logs; do run run "$n" --execute; check "$n needs root" "$code" 2; done
check 'nothing ran so far' "$([ -e "$box/calls" ] && echo ran || echo none)" none
run run homebrew --execute; check 'runs homebrew' "$code $(cat "$box/calls")" '0 brew cleanup'
fakeid 0; rm "$box/calls"
run run apt --execute; check 'runs apt as root' "$code $(cat "$box/calls")" '0 apt-get clean'
FAKE=3 run run apt --execute; check 'reports a failed command' "$code" 1
echo "$bad failed"; [ "$bad" = 0 ]
