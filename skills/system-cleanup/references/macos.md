# macOS

Some folders need Full Disk Access to measure. Report them as not measured; do not ask the user to grant it just for a scan. "Purgeable" space and local snapshots can make free space change late.

## Safe
| Item | Location | How to clear |
|---|---|---|
| App caches | one app folder at a time in `~/Library/Caches` | script, app closed |
| Logs | one app folder at a time in `~/Library/Logs` | script |
| Xcode build data | `~/Library/Developer/Xcode/DerivedData` | script, Xcode closed |
| Homebrew | `brew --cache` | preview with `brew cleanup -n`, then `brew cleanup` |
| npm | `~/.npm/_cacache` | `npm cache clean --force` |
| pip | `~/Library/Caches/pip` | `python3 -m pip cache purge` |

## Ask
- Downloads, especially `.dmg`, `.pkg` and `.zip` files
- iPhone backups in `~/Library/Application Support/MobileSync/Backup`: the user manages these in Finder
- Xcode archives and simulators
- Docker: show `docker system df`. Never prune volumes
- Trash and local Time Machine snapshots: the user handles these

## Never
`/System`, `/Library`, `/usr`, `/private/var/db`, `~/Library/Application Support`, `~/Library/Containers`, `~/Library/Keychains`, `~/Library/Mail`, `~/Library/Caches/pypoetry/virtualenvs`, photo libraries, `.ssh`, `.aws`, `.claude`
