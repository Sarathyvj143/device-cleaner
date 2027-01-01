# Windows

`%LOCALAPPDATA%` is usually `C:\Users\<name>\AppData\Local`.

## Safe
| Item | Location | How to clear |
|---|---|---|
| User temp | `%LOCALAPPDATA%\Temp` | script, 24 hours |
| Crash dumps and error reports | `%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Microsoft\Windows\WER` | script |
| Graphics cache | `%LOCALAPPDATA%\D3DSCache` | script |
| Chrome, Edge, Brave, and apps built the same way (VS Code, Postman, Teams and others) | `Cache`, `Code Cache`, `GPUCache`, `Dawn*Cache`, `CachedData`, `CachedExtensionVSIXs`, `Crashpad` inside an app profile | script, app closed |
| Firefox | `%LOCALAPPDATA%\Mozilla\Firefox\Profiles\*\cache2` | script, browser closed |
| npm | `%LOCALAPPDATA%\npm-cache\_cacache` | `npm cache clean --force` |
| pip | `%LOCALAPPDATA%\pip\Cache` | `python -m pip cache purge` |
| Yarn, NuGet | `%LOCALAPPDATA%\Yarn\Cache`, `%LOCALAPPDATA%\NuGet\v3-cache` | script |

The scan marks each cache folder **SAFE** or **CHECK FIRST**, using the same rules as the cleaning script. Only the SAFE list belongs in this group.

Leave `npm-cache\_npx` alone: running tools may be using it.

## Ask
- Downloads, especially old `.exe`, `.msi`, `.zip` and `.iso` files
- Recycle Bin: the user empties it
- **Windows Update files, `Windows.old`, `C:\Windows\Temp`, system crash dumps:** the user opens Settings > System > Storage > Temporary files and picks what to remove. Windows clears them safely itself. Explain the choices: Windows Update Cleanup, Delivery Optimization Files, error reports and dumps. Leave **Downloads** unticked there. Removing previous Windows versions ends the option to go back
- **`WinSxS`:** an administrator can run `Dism /Online /Cleanup-Image /AnalyzeComponentStore`, then `/StartComponentCleanup` if it is recommended. Do not use `/ResetBase`
- **`LiveKernelReports`:** crash reports for hardware and drivers. Useful only when investigating a crash. If Settings does not offer them, an administrator can delete the `.dmp` files
- **CHECK FIRST cache folders:** look each one up. `Service Worker\CacheStorage` holds offline website data: clear it in the browser's settings. Packaged apps (`Packages\<app>\LocalCache`) can keep sign-in data there: use the app's own clear-cache option, or Settings > Apps > the app > Advanced options
- **Possible leftovers of removed apps:** a guess based on names and dates. Confirm with the user that the app is gone, and check what the folder is. It may hold saved work, licences or wallets. Move approved ones with mode `Hold`, and suggest waiting a few weeks before clearing the holding folder
- **Developer tools:** `uv cache clean`, `pnpm store prune`, `conda clean --all`, old Playwright browsers, unused VS Code extensions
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
`%LOCALAPPDATA%\Packages` and `Package Cache` folders as a whole (needed to run, repair or uninstall apps), `C:\Windows\SoftwareDistribution` by hand, `.claude\plugins\cache` (installed plugins), `%LOCALAPPDATA%\Microsoft\Windows\INetCache` (Outlook keeps opened attachments there, sometimes the only edited copy), `C:\Windows` (including `WinSxS` and `Installer`), `Program Files`, `ProgramData`, `pagefile.sys`, registry cleaning, browser profiles outside the cache folders, `.ssh`, `.aws`, `.claude`
