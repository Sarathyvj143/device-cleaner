# device-cleaner

A Claude Code plugin that finds what is using space on your computer or USB-connected phone, explains what is safe to clear, and clears only what you approve.

## Install

```
/plugin marketplace add Sarathyvj143/device-cleaner
/plugin install device-cleaner@cleaner-plugin
```

Then run `/device-cleaner:setup`. It asks whether you want to clean this computer or a phone, and checks only what that needs. For a computer you can skip it and go straight to `/device-cleaner:scan`.

## Commands

| Command | What it does |
|---|---|
| `/device-cleaner:setup` | Asks computer or phone, then offers to install only what is missing for it |
| `/device-cleaner:scan` | Reports disks, users, apps, large folders and what is safe to clear. Deletes nothing |
| `/device-cleaner:clean` | Clears the groups you approve and reports the space freed |
| `/device-cleaner:phone` | Checks an Android phone or iPhone over USB |

## Safety

- On computers, cleanup goes through a small script that accepts only known cache folders and refuses every other path. It previews by default and never follows links.
- The scan and the cleaner use the same rules on Windows, so a folder is marked safe only if the cleaner would accept it.
- Files in Downloads, and leftovers of removed apps, are moved to `device-cleaner-trash` in your home folder, so you can get them back.
- Built-in system commands, such as Windows' own removal of old updates, run through a second script with a fixed list. Each needs its own approval, and the script never asks for administrator rights.
- On Windows, developer files such as `node_modules` go through a third script. It removes an item only if it can be installed again and nothing is using it, and it says why it refuses others. These items are deleted, not held.
- A few tools, such as npm, are cleared with their own cleanup commands.
- Claude is instructed to use the script, but the script cannot stop Claude from running other commands. Keep Claude Code's permission prompts on, and read each command before you approve it.
- Phone files do not go through the script. They are copied to your computer before deletion.
- Web lookups use generic app and folder names only.

## Status

| System | Status |
|---|---|
| Windows 11 | Safety and measuring scripts tested |
| Linux (Ubuntu) | Safety script tested |
| macOS | Not tested yet |
| Android | Not tested yet. Cache clearing varies by phone |
| iPhone | Not tested yet. Reports storage and guides you; cannot clear app caches |

## Tests

```
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-safe-clear.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-measure.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-system-commands.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-dev-clear.ps1
bash tests/test-safe-clear.sh
bash tests/test-system-commands.sh
```

## License

MIT
