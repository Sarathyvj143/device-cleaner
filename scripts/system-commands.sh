#!/usr/bin/env bash
# Finds which built-in cleanup commands this Mac or Linux computer supports, and runs one by name.
# Only the commands below can run. Nothing changes unless --execute is given. Never uses sudo.
#   system-commands.sh list
#   system-commands.sh run <name> [--execute]
# Exit codes: 0 done, 1 the command failed, 2 refused
set -u
deny() { echo "REFUSED: $1"; exit 2; }
has() { command -v "$1" >/dev/null 2>&1; }

names="homebrew simulators apt dnf pacman logs flatpak"
pick() {
    root=no; supported=no; cost="Packages are downloaded again when needed."
    case "$1" in
        homebrew) cmd=(brew cleanup); has brew && supported=yes; cost="Old versions of Homebrew apps are removed. Preview with: brew cleanup -n" ;;
        simulators) cmd=(xcrun simctl delete unavailable); [ "$(uname -s)" = Darwin ] && xcrun --find simctl >/dev/null 2>&1 && supported=yes; cost="Removes iPhone simulators that the installed Xcode can no longer run, with their data." ;;
        apt) cmd=(apt-get clean); root=yes; has apt-get && supported=yes ;;
        dnf) cmd=(dnf clean packages); root=yes; has dnf && supported=yes ;;
        pacman) cmd=(paccache -r); root=yes; has paccache && supported=yes; cost="Keeps the three newest versions of each package." ;;
        logs) cmd=(journalctl --vacuum-time=30d); root=yes; has journalctl && supported=yes; cost="System logs older than 30 days are lost." ;;
        flatpak) cmd=(flatpak uninstall --unused -y); has flatpak && supported=yes; cost="Removes runtimes that no installed app uses." ;;
        *) return 1 ;;
    esac
}

case "${1:-list}" in
    list)
        echo "System: $(uname -sr), root: $([ "$(id -u)" = 0 ] && echo yes || echo no)"
        for n in $names; do
            pick "$n"
            [ "$supported" = yes ] || continue
            echo "supported  $n  |  ${cmd[*]}"
            echo "  administrator needed: $root"
            echo "  cost: $cost"
        done
        [ "$(uname -s)" = Darwin ] && echo "the user runs it  Storage settings  |  System Settings > General > Storage"
        exit 0 ;;
    run) ;;
    *) deny "use list or run" ;;
esac

[ $# -ge 2 ] && [ $# -le 3 ] || deny "use: run <name> [--execute]"
pick "$2" || deny "unknown command name. Use one of: $names"
[ "$supported" = yes ] || deny "this computer does not support $2"
case "${3:-}" in
    '') echo "PREVIEW: would run  ${cmd[*]}"; echo "cost: $cost"; exit 0 ;;
    --execute) ;;
    *) deny "unknown option: $3" ;;
esac
[ "$root" = no ] || [ "$(id -u)" = 0 ] || deny "needs administrator rights. The user can run: sudo ${cmd[*]}"
free() { df -Pk / | awk 'NR==2 {printf "%.2f GB", $4/1048576}'; }
before=$(free)
"${cmd[@]}" </dev/null || { echo "FAILED: ${cmd[*]}"; exit 1; }
echo "DONE: ${cmd[*]} | free space $before before, $(free) after"
