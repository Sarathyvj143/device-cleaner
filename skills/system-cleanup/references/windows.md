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
- **Windows Update files, `Windows.old`, `C:\Windows\Temp`, system crash dumps:** the user opens Settings > System > Storage > Temporary files and picks what to remove. Windows clears them safely itself. Explain the choices: Windows Update Cleanup, Delivery Optimization Files, error reports and dumps. Leave **Downloads** unticked there. Removing previous Windows versions ends the option to go back
- **`WinSxS`:** optional check, only after a yes. As administrator, `Dism /Online /Cleanup-Image /AnalyzeComponentStore` says whether cleanup is recommended. It can take over five minutes, keeps the processor busy and uses about 1 GB of temporary space, so skip it when the disk is nearly full. If it recommends cleanup, run the command script's `old-updates` after another yes. Do not use `/ResetBase`
- **`LiveKernelReports`:** crash reports for hardware and drivers. Useful only when investigating a crash. If Settings does not offer them, an administrator can delete the `.dmp` files
- **Several versions side by side:** use the tool that installed them: `nvm uninstall <version>` for Node.js, `npx playwright uninstall` for browsers, Visual Studio Installer for its parts. Never remove the version in use
- **Project build folders** such as `node_modules` and `.venv`: list them per project with the date the project last changed. The user deletes the ones for projects they no longer run. The cleaning script refuses them
- **CHECK FIRST cache folders:** look each one up. `Service Worker\CacheStorage` holds offline website data: clear it in the browser's settings. Packaged apps (`Packages\<app>\LocalCache`) can keep sign-in data there: use the app's own clear-cache option, or Settings > Apps > the app > Advanced options
- **Possible leftovers of removed apps:** a guess based on names and dates. Confirm with the user that the app is gone, and check what the folder is. It may hold saved work, licences or wallets. Move approved ones with mode `Hold`, and suggest waiting a few weeks before clearing the holding folder
- **Developer tools:** `uv cache clean`, `pnpm store prune`, `conda clean --all`, old Playwright browsers, unused VS Code extensions
- Docker: show `docker system df`. Never prune volumes, because they can hold databases
- Hibernation file: the command script's `hibernation-off` frees it, but also disables Fast Startup
- Recycle Bin: the command script's `recycle-bin`, after the user has looked inside

## Built-in cleanup commands
The scan lists the ones this computer supports. Run them only through `system-commands.ps1`.

| Name | Works on | Microsoft's page |
|---|---|---|
| `old-updates` | Windows 10 and later | https://learn.microsoft.com/windows-hardware/manufacture/desktop/clean-up-the-winsxs-folder |
| `update-sharing-cache` | Windows with the DeliveryOptimization module | https://learn.microsoft.com/powershell/module/deliveryoptimization/delete-deliveryoptimizationcache |
| `hibernation-off` | computers with hibernation on | https://learn.microsoft.com/windows-hardware/design/device-experiences/powercfg-command-line-options |
| `compress-windows` | Windows 10 and later | https://learn.microsoft.com/windows-server/administration/windows-commands/compact |
| `recycle-bin` | all | https://learn.microsoft.com/powershell/module/microsoft.powershell.management/clear-recyclebin |
| Disk Cleanup, `cleanmgr` | Windows 10, 11 and Server with a desktop. The user runs it | https://learn.microsoft.com/windows-server/administration/windows-commands/cleanmgr |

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
