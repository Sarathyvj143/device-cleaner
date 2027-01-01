#!/usr/bin/env bash
# Runs against a temporary HOME, so it never touches your real files.
script="$(cd "$(dirname "$0")/../scripts" && pwd)/safe-clear.sh"
HOME=$(mktemp -d "$HOME/device-cleaner-test.XXXXXX") || exit 1; export HOME  # not /tmp, which is an allowed folder
trap 'rm -rf -- "$HOME"' EXIT
bad=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; bad=$((bad+1)); fi; }
refuses() { bash "$script" "$@" >/dev/null 2>&1; rc=$?; ok "refuses $*" "[ $rc -eq 2 ]"; }
c="$HOME/.cache/app"
mkdir -p "$c/sub" "$HOME/Documents" "$HOME/Downloads" "$HOME/.ssh"
echo a > "$c/sub/a b.txt"; echo keep > "$HOME/Documents/keep.txt"; echo d > "$HOME/Downloads/-odd name.txt"
ln -s "$HOME/Documents" "$HOME/.cache/link" 2>/dev/null
for p in / /etc /usr "$HOME" "$HOME/.cache" "$HOME/Documents" "$HOME/.ssh" "$c/../../Documents" relative; do refuses cache "$p"; done
if [ -L "$HOME/.cache/link" ]; then refuses cache "$HOME/.cache/link"; refuses cache "$HOME/.cache/link/"; ln -s "$HOME/Documents" "$c/link"; else echo "skip links not supported here"; fi
refuses cache "$c" --older-than-hours x
v="$HOME/.cache/pypoetry/virtualenvs/env"; mkdir -p "$v/empty"; echo v > "$v/python"; echo c > "$HOME/.cache/pypoetry/pkg"
refuses cache "$v"
bash "$script" cache "$HOME/.cache/pypoetry" --older-than-hours 0 --execute
ok "keeps Python environments" '[ -f "$v/python" ] && [ -d "$v/empty" ] && [ ! -e "$HOME/.cache/pypoetry/pkg" ]'
mkdir -p "$HOME/.cache/locked/in"; echo x > "$HOME/.cache/locked/in/f"; chmod 000 "$HOME/.cache/locked/in"
if ls "$HOME/.cache/locked/in" >/dev/null 2>&1; then echo "skip unreadable folders cannot be made here"; else
  bash "$script" cache "$HOME/.cache/locked" --older-than-hours 0 --execute; rc=$?; ok "reports unreadable folders" "[ $rc -eq 1 ]"; fi
chmod 700 "$HOME/.cache/locked/in"
refuses hold "$HOME/Documents/keep.txt"
refuses hold "$HOME/Downloads"
bash "$script" cache "$c" --older-than-hours 0; ok "preview deletes nothing" '[ -f "$c/sub/a b.txt" ]'
bash "$script" cache "$c" --execute; ok "keeps recent files" '[ -f "$c/sub/a b.txt" ]'
bash "$script" cache "$c" --older-than-hours 0 --execute; ok "full clear removes files and empty folders" '[ ! -e "$c/sub" ] && [ -d "$c" ]'
ok "never follows links" '[ -f "$HOME/Documents/keep.txt" ]'
bash "$script" hold "$HOME/Downloads/-odd name.txt" --execute
ok "hold moves the item and keeps it" '[ ! -e "$HOME/Downloads/-odd name.txt" ] && [ -n "$(find "$HOME/device-cleaner-trash" -name "*odd name.txt")" ]'
echo "$bad failed"; [ $bad -eq 0 ]
