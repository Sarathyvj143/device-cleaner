# Linux

## Safe
| Item | Location | How to clear |
|---|---|---|
| App caches | one app folder at a time in `~/.cache` | script, app closed |
| Thumbnails | `~/.cache/thumbnails` | script |
| Your own old temp files | `/tmp`, `/var/tmp` | script, 24 hours or more |
| npm | `~/.npm/_cacache` | `npm cache clean --force` |
| pip | `~/.cache/pip` | `python3 -m pip cache purge` |

## Ask
- Downloads
- Downloaded AI models such as `~/.cache/huggingface` and `~/.cache/torch`: large to download again
- Package caches, system logs and unused Flatpak runtimes: see the built-in commands below. Show `journalctl --disk-usage` for logs
- Docker: show `docker system df`. Never prune volumes
- Apps built on Chromium: `Cache`, `Code Cache` and `GPUCache` in `~/.config/<app>`. The script refuses these, so report the size and point to the app's own option
- Possible leftovers of removed apps in `~/.config` and `~/.local/share`: compare with the installed packages and ask
- Old Snap versions: `snap list --all` shows them as disabled

On a server, treat everything as **Ask**: other people or services may depend on it.

## Built-in cleanup commands
`system-commands.sh list` shows what this computer supports: `apt` (Ubuntu, Debian), `dnf` (Fedora, Red Hat), `pacman` (Arch), `logs` (systemd), `flatpak` and `homebrew`. Those that need root are refused for a normal user, and the script prints the `sudo` command for the user to run.

## Never
`/boot`, `/etc`, `/usr`, `/var/lib`, old kernels by hand, `~/.config`, `~/.local/share`, `~/.cache/pypoetry/virtualenvs`, `.ssh`, `.gnupg`, `.aws`, `.claude`
