---
description: Start here - choose computer or phone, then install only what that choice needs
argument-hint: "[computer|android|iphone]"
---

# Setup

Request: $ARGUMENTS

1. **Ask first, before checking anything:** "What do you want to clean: this computer, an Android phone or an iPhone?" Skip the question only if the request above already answers it.
2. Detect the computer's OS, version and CPU type.
3. **Computer:** nothing extra is needed. Confirm the scripts for this OS exist in `${CLAUDE_PLUGIN_ROOT}/scripts/`, then offer to start `/device-cleaner:scan` now. Do not check or mention phone tools.
4. **Phone:** detect the package managers (`winget`, `brew`, `apt`, `dnf`, `pacman`) and check only the tool for that phone:

| Phone | Computer | Check | Install |
|---|---|---|---|
| Android | Windows | `adb version` | `winget install --id Google.PlatformTools -e` |
| Android | macOS | `adb version` | `brew install --cask android-platform-tools` |
| Android | Linux | `adb version` | the distribution's package, usually `adb` or `android-tools` |
| iPhone | Windows | Apple Devices or iTunes installed | the Apple Devices app from the Microsoft Store |
| iPhone | macOS | `ideviceinfo --version` | `brew install libimobiledevice` |
| iPhone | Linux | `ideviceinfo --version` | the distribution's package, usually `libimobiledevice-utils` |

5. If the tool is missing, show the exact install command and its source. Run it only after a yes. If it needs an administrator password, give the user the command to run.
6. Check again. A new terminal may be needed before a new tool is found. If it cannot be installed, say that phone cleanup is unavailable and that computer cleanup still works.
7. Help the user connect the phone using the **Connect** part of `${CLAUDE_PLUGIN_ROOT}/skills/phone-cleanup/references/android.md` or `iphone.md`, then tell them to type `/device-cleaner:phone`.
