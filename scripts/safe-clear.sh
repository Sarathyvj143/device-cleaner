#!/usr/bin/env bash
# Clears known cache folders, or moves one Downloads item to a holding folder.
# Every other path is refused. Nothing changes unless --execute is given.
#
#   safe-clear.sh cache <folder> [--older-than-hours N] [--execute]
#   safe-clear.sh hold  <item in Downloads> [--execute]
#
# Exit codes: 0 done, 1 finished but some items could not be removed, 2 refused
# Works with the bash 3.2 that ships with macOS.
set -u

deny() { echo "REFUSED: $1"; exit 2; }

[ $# -ge 2 ] || deny "usage: safe-clear.sh cache|hold <path> [--older-than-hours N] [--execute]"
mode=$1; path=$2; shift 2
hours=24; execute=0
while [ $# -gt 0 ]; do
  case $1 in
    --execute) execute=1 ;;
    --older-than-hours) shift; hours=${1:-} ;;
    *) deny "unknown option: $1" ;;
  esac
  shift
done
case $hours in ''|*[!0-9]*|??????*) deny "hours must be a whole number" ;; esac
hours=$((10#$hours))
[ "$(id -u)" -ne 0 ] || deny "do not run this as root"
case $path in /*) ;; *) deny "use a full path" ;; esac
[ -n "${HOME:-}" ] && home=$(cd -P -- "$HOME" 2>/dev/null && pwd -P) || deny "no home folder"
[ "$home" != / ] || deny "home folder is /"
[ ! -L "${path%/}" ] || deny "path is a link"
[ -e "$path" ] || deny "not found: $path"
hold="$home/device-cleaner-trash"

# Resolve links, so a link cannot lead outside the allowed folders.
if [ -d "$path" ]; then
  full=$(cd -P -- "$path" 2>/dev/null && pwd -P) || deny "cannot open: $path"
else
  parent=$(cd -P -- "$(dirname -- "$path")" 2>/dev/null && pwd -P) || deny "cannot open: $path"
  full="$parent/$(basename -- "$path")"
fi

case $mode in
  hold)
    case $full in "$home/Downloads/"?*) ;; *) deny "only items inside your Downloads folder can be moved" ;; esac
    if [ $execute -eq 0 ]; then echo "PREVIEW: would move $full to $hold"; exit 0; fi
    target="$hold/$(date +%Y%m%d-%H%M%S)-$$"
    mkdir -p -- "$target" && mv -- "$full" "$target/" || { echo "FAILED: could not move $full"; exit 1; }
    echo "MOVED: $full to $target (space is freed only when the holding folder is cleared)"
    exit 0 ;;
  cache) ;;
  *) deny "mode must be cache or hold" ;;
esac

[ -d "$full" ] || deny "cache mode needs a folder"
# Shared parents such as ~/.cache must be cleared one app folder at a time.
case $full in
  "$hold"|"$hold"/*) ;;
  "$home/.npm/_cacache"|"$home/.npm/_cacache"/*) ;;
  "$home/Library/Caches/"?*|"$home/Library/Logs/"?*) ;;
  "$home/Library/Developer/Xcode/DerivedData"|"$home/Library/Developer/Xcode/DerivedData"/*) ;;
  "$home/.cache/"?*) ;;
  /tmp|/tmp/*|/private/tmp|/private/tmp/*|/var/tmp|/var/tmp/*|/private/var/tmp|/private/var/tmp/*) ;;
  *) deny "not a known cache folder: $full" ;;
esac
case $full/ in
  */tmp/claude*) deny "Claude session files are in use" ;;
  */virtualenvs/*) deny "Python environments are not a cache" ;;
esac

# Poetry keeps working Python environments inside its cache folder.
skip=(-user "$(id -u)" ! -path '*/tmp/claude*' ! -path '*/virtualenvs' ! -path '*/virtualenvs/*')
tests=(-type f "${skip[@]}")
if [ "$hours" -gt 0 ]; then tests+=(-mmin "+$((hours * 60))" -cmin "+$((hours * 60))"); fi

count() { find "$full" -xdev "${tests[@]}" -exec printf '%.0sx' {} + 2>/dev/null | wc -c | tr -d ' '; }
kb() { find "$full" -xdev "${tests[@]}" -exec du -k {} + 2>/dev/null | awk '{s+=$1} END {print s+0}'; }
unreadable() { find "$full" -xdev "${tests[@]}" 2>&1 >/dev/null | wc -l | tr -d ' '; }
files=$(count); size=$(kb); errors=$(unreadable)
if [ $execute -eq 0 ]; then
  echo "PREVIEW: $full | files $files | $((size / 1024)) MB | could not access $errors"
  [ "$errors" -eq 0 ] || exit 1
  exit 0
fi
find "$full" -xdev "${tests[@]}" -exec rm -f -- {} + 2>/dev/null
# Recent empty folders may belong to a running program, so remove them only on a full clear.
if [ "$hours" -eq 0 ]; then find "$full" -mindepth 1 -xdev -type d "${skip[@]}" -empty -delete 2>/dev/null; fi
left=$(count); left_kb=$(kb)
echo "CLEARED: $full | files $((files - left)) | $(((size - left_kb) / 1024)) MB | could not remove $left | could not access $errors"
[ "$left" -eq 0 ] && [ "$errors" -eq 0 ] || exit 1
