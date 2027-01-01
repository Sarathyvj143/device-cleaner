# Android

## Connect
1. On the phone: Settings > About phone, tap Build number seven times, then turn on USB debugging in Developer options.
2. Connect USB, unlock the phone, and accept the prompt.
3. `adb devices -l` must show `device`. `unauthorized` means the prompt was not accepted. Nothing listed usually means a charge-only cable or a missing driver.

## Scan (read-only)
On Windows run `adb` from PowerShell. Git Bash rewrites paths such as `/sdcard`. If only Git Bash is available, set `MSYS_NO_PATHCONV=1` for each command and use Windows-style paths for the computer side.

```
adb -s <id> shell getprop ro.product.model
adb -s <id> shell getprop ro.build.version.release
adb -s <id> shell df -h /data
adb -s <id> shell dumpsys diskstats
adb -s <id> shell pm list packages -3
adb -s <id> shell "du -sh /sdcard/* 2>/dev/null"
adb -s <id> shell "find /sdcard/DCIM /sdcard/Movies /sdcard/Download -type f -size +50M -exec ls -l {} + 2>/dev/null"
```
`dumpsys diskstats` lists app, data and cache sizes. They can be hours old, so use them only to rank apps.

## Clean
- **App caches:** `adb -s <id> shell pm trim-caches 999G` asks Android to clear app caches. Results differ by phone and version, so compare `df` before and after. If nothing changed, say so and point to Settings > Apps > the app > Storage > Clear cache.
- **Media and downloads:** only files the user approved, inside `/sdcard/DCIM`, `/sdcard/Movies`, `/sdcard/Pictures` or `/sdcard/Download`. For each file:
  1. Make a new backup folder, such as `phone-backup-<date>-<time>` in the user's home folder, never in a temp folder. Keep the phone's folder structure inside it, so files with the same name do not overwrite each other. Never overwrite an existing file.
  2. Copy: `adb -s <id> pull '/sdcard/Download/my file.mp4' '<backup>/Download/my file.mp4'`
  3. Compare the copy's size in bytes with `adb -s <id> shell "stat -c %s '/sdcard/Download/my file.mp4'"`. If they differ, stop.
  4. Delete: `adb -s <id> shell "rm -- '/sdcard/Download/my file.mp4'"`

  If a name contains a quote, `$`, a backtick or a backslash, have the user delete it on the phone. Tell the user where the backup is.
- **Unused apps:** the user uninstalls them on the phone.

## Never
`pm clear` (it erases logins and app data), `pm uninstall` on system apps, `/sdcard/Android/data`, `/sdcard/Android/media` (often chat media), `wipe`, `format`, fastboot commands
