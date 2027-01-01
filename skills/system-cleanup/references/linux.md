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
- Package caches, which need administrator rights, so the user runs them: `sudo apt clean`, `sudo dnf clean packages`, `sudo paccache -r`
- System logs: show `journalctl --disk-usage`. The user can run `sudo journalctl --vacuum-time=30d`
- Unused Flatpak runtimes: `flatpak uninstall --unused`
- Docker: show `docker system df`. Never prune volumes
- Apps built on Chromium: `Cache`, `Code Cache` and `GPUCache` in `~/.config/<app>`. The script refuses these, so report the size and point to the app's own option
- Possible leftovers of removed apps in `~/.config` and `~/.local/share`: compare with the installed packages and ask
- Old Snap versions: `snap list --all` shows them as disabled

On a server, treat everything as **Ask**: other people or services may depend on it.

## Never
`/boot`, `/etc`, `/usr`, `/var/lib`, old kernels by hand, `~/.config`, `~/.local/share`, `~/.cache/pypoetry/virtualenvs`, `.ssh`, `.gnupg`, `.aws`, `.claude`
