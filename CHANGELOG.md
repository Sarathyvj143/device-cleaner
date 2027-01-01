# Changelog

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
