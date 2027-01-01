---
description: Check this computer and install anything device-cleaner needs, after you agree
argument-hint: "[computer|android|iphone]"
---

# Setup

Request: $ARGUMENTS

1. Detect the OS, version, CPU type and package managers (`winget`, `brew`, `apt`, `dnf`, `pacman`).
2. Computer cleanup needs nothing extra. Confirm the safety script for this OS exists in `${CLAUDE_PLUGIN_ROOT}/scripts/`.
3. If the user wants phone support, or has not said, ask: Android, iPhone or neither. Check only the tools for that choice:

| Phone | Computer | Check | Install |
|---|---|---|---|
| Android | Windows | `adb version` | `winget install --id Google.PlatformTools -e` |
| Android | macOS | `adb version` | `brew install --cask android-platform-tools` |
| Android | Linux | `adb version` | the distribution's package, usually `adb` or `android-tools` |
| iPhone | Windows | Apple Devices or iTunes installed | the Apple Devices app from the Microsoft Store |
| iPhone | macOS | `ideviceinfo --version` | `brew install libimobiledevice` |
| iPhone | Linux | `ideviceinfo --version` | the distribution's package, usually `libimobiledevice-utils` |

4. Show the exact install command and its source. Run it only after a yes. If it needs an administrator password, give the user the command to run.
5. Check again. A new terminal may be needed before a new tool is found.
6. If a tool cannot be installed, say which feature is unavailable and carry on with the rest.
7. Finish with what is ready and the next command: `/device-cleaner:scan` or `/device-cleaner:phone`.
