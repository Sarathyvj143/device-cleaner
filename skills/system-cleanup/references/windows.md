# Windows

`%LOCALAPPDATA%` is usually `C:\Users\<name>\AppData\Local`.

## Safe
| Item | Location | How to clear |
|---|---|---|
| User temp | `%LOCALAPPDATA%\Temp` | script, 24 hours |
| Crash dumps and error reports | `%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Microsoft\Windows\WER` | script |
| Graphics cache | `%LOCALAPPDATA%\D3DSCache` | script |
| Chrome, Edge, Brave | `Cache`, `Code Cache`, `GPUCache` in each profile under `User Data` | script, browser closed |
| Firefox | `%LOCALAPPDATA%\Mozilla\Firefox\Profiles\*\cache2` | script, browser closed |
| npm | `%LOCALAPPDATA%\npm-cache\_cacache` | `npm cache clean --force` |
| pip | `%LOCALAPPDATA%\pip\Cache` | `python -m pip cache purge` |
| Yarn, NuGet | `%LOCALAPPDATA%\Yarn\Cache`, `%LOCALAPPDATA%\NuGet\v3-cache` | script |

Leave `npm-cache\_npx` alone: running tools may be using it.

## Ask
- Downloads, especially old `.exe`, `.msi`, `.zip` and `.iso` files
- Recycle Bin: the user empties it
- Windows Update leftovers, `Windows.old`, `C:\Windows\Temp`: the user runs Settings > System > Storage > Cleanup recommendations. Removing `Windows.old` ends the option to go back to the previous version
- Docker: show `docker system df`. Never prune volumes, because they can hold databases
- Hibernation file: turning hibernation off frees space but also disables Fast Startup

## Space that is not in normal folders
| Item | What it is |
|---|---|
| `pagefile.sys`, `swapfile.sys` | memory overflow, managed by Windows |
| `hiberfil.sys` | hibernation and Fast Startup |
| `System Volume Information` | restore points and file history snapshots. The user can limit it in System Protection settings |
| `Recovery` | Windows repair files |
| NTFS file index | the list of every file on the disk. Cannot be cleared |

## Never
`%LOCALAPPDATA%\Microsoft\Windows\INetCache` (Outlook keeps opened attachments there, sometimes the only edited copy), `C:\Windows` (including `WinSxS` and `Installer`), `Program Files`, `ProgramData`, `pagefile.sys`, registry cleaning, browser profiles outside the cache folders, `.ssh`, `.aws`, `.claude`
