# Changelog

## 0.1.8

- Windows scans check developer files one by one and say which can be removed and which are still needed: build folders, Node.js versions, Playwright browsers, Visual Studio setup files, unfinished extensions, crash reports and Rust
- Approved items are removed by a new script that checks again first. It refuses build folders that could not be reinstalled, are in use or are kept in git
- The cleaning steps now check for apps that keep running after their window is closed

## 0.1.7

- Scans find which built-in cleanup commands your system supports, and the report suggests which are worth running
- Approved commands run through a small script with a fixed list: old Windows updates, update sharing cache, hibernation, Windows compression and the Recycle Bin on Windows; Homebrew, apt, dnf, pacman, system logs, Flatpak and Xcode simulators on macOS and Linux
- Fixed: the safe total counted Claude Code's own session files, which the cleaner keeps

## 0.1.6

- Scans go level by level through the user profile, Windows, program folders and app data, and say what can be cleared at each level
- Windows Update files are always reported, even when empty
- Finds old versions kept side by side and project build folders
- Fixed: the safe total could count some folders twice or include npm tools that must be kept
- Reports show every large folder in the user profile, and scans have more time on slower disks

## 0.1.5

- Windows scans look inside app data: caches in every app, Windows Update files, crash dumps and possible leftovers of removed apps
- The cleaner accepts caches of apps built on Chromium, such as VS Code, after checking the folder layout
- Old app data can be moved to the holding folder if nothing in it changed for 180 days

## 0.1.4

- Windows scans measure the whole disk and check that the parts add up to the used space
- Sizes are space used on disk, and hard-linked files count once

## 0.1.3

- Personal folders are never offered for clearing

## 0.1.2

- Setup asks "computer or phone?" first and checks only what that choice needs

## 0.1.1

- Windows scans use a fast read-only script with a time limit

## 0.1.0

First version.

- Commands: `setup`, `scan`, `clean`, `phone`
- Safety script for Windows, macOS and Linux that clears only known cache folders
- Guides for Android and iPhone storage
