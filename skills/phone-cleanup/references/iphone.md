# iPhone

There is no supported way known to this plugin to clear app caches over USB. Say this at the start so the user knows what to expect.

## Connect
Connect USB, unlock the phone, tap Trust and enter the passcode on the phone.

## Scan (read-only)
macOS and Linux, with `libimobiledevice`:
```
idevice_id -l
ideviceinfo -u <id> -k ProductType
ideviceinfo -u <id> -k ProductVersion
ideviceinfo -u <id> -q com.apple.disk_usage
```
Windows: the phone appears in File Explorer as Apple iPhone, showing only photos and videos. For the full breakdown ask the user to open Settings > General > iPhone Storage and read out the largest items.

## Clean (the user does these on the phone)
- Copy photos and videos to the computer first: Photos app on Windows, Image Capture on macOS. Check the copies open.
- Delete large videos in Photos, then empty Recently Deleted. Space is not freed until then. With iCloud Photos on, this deletes them on every device.
- Settings > General > iPhone Storage: use Offload App for unused apps. It keeps their data.
- Settings > Apps > Safari > Clear History and Website Data. This also signs the user out of websites.
- Messages: review large attachments in iPhone Storage.

## Never
Delete files over USB, erase the phone, or remove backups without the user checking them
