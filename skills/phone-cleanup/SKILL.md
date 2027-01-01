---
name: phone-cleanup
description: Use when the user wants to check storage or free space on an Android phone or iPhone connected to the computer by USB
---

# Phone cleanup

1. Ask whether it is Android or iPhone if that is not clear. Read only the matching file: [Android](references/android.md) or [iPhone](references/iphone.md).
2. Check that the needed tool is installed. If not, run the `/device-cleaner:setup` steps for that phone.
3. Connect as the file describes. The user unlocks the phone and accepts the prompt on it. If several devices are connected, ask which one and use its ID in every command.
4. Send the `device-cleaner:phone-scanner` agent the full path of that file and the device ID.
5. Report space used by apps, media and downloads, in three groups: **Safe** (app caches), **Ask** (media, downloads, unused apps), **Never** (app data, messages, system files).
6. Get a clear yes for each group or file, then follow the file's **Clean** part.
7. Measure again and report the real difference.

## Rules
- Deleting over USB skips the phone's recycle bin. Copy a file to the computer and check that the sizes match before deleting it.
- Delete one exact file at a time. No wildcards and no folders.
- Photos may also sync to a cloud account, so deleting one here can delete it there too. Say so before asking.
- Never root, jailbreak, unlock or factory reset a phone. Never recommend "cleaner" apps.
- When finished, suggest turning USB debugging off on Android.
