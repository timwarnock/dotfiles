# DeskWatch

Locks the Mac when you leave the desk, using the presence sensor in a Dell WB7022 webcam. Does nothing when that webcam isn't connected.

- **Sensor says you left:** locks. If something is still within 900 mm, it takes a photo first and locks only if nobody is in it.
- **Sensor says you're there, but the distance is past 900 mm for 3 readings in a row** (the empty-chair case): takes a photo and locks if nobody is in it. It doesn't check again until the distance drops under 800 mm or the sensor says you left.
- **Screen locked:** no photo checks.
- **Photos:** `~/Pictures/desk-snapshots/locked` (when it locked) and `~/Pictures/desk-snapshots/unlocked` (after you unlock at the desk), newest 21 of each. A check photo with you in it is deleted.
- The monitor resets its USB hub after waking; DeskWatch waits for the camera and sensor to come back.

## Install

```sh
./install.sh
```

Builds `~/Applications/DeskWatch.app`, signs it with a local `DeskWatch Local Signing` identity (created in the login keychain if missing, so permissions survive rebuilds), and starts it at login with the launch agent `~/Library/LaunchAgents/local.deskwatch.plist`. Run it again after any change.

First time only: System Settings → Privacy & Security, turn on DeskWatch under **Camera** and **Input Monitoring** (Input Monitoring: click +, press ⌘⇧G, type `~/Applications/DeskWatch.app`).

## Use

- Log: `~/Library/Logs/DeskWatch.log`
- Restart: `launchctl kickstart -k gui/$(id -u)/local.deskwatch`
- Stop until next login: `launchctl bootout gui/$(id -u)/local.deskwatch`
- Remove: stop it, then delete `~/Library/LaunchAgents/local.deskwatch.plist` and `~/Applications/DeskWatch.app`
- Settings, with `defaults write local.deskwatch <key> <value>`:
  - `seatedLimitMillimeters` (default 900)
  - `resetBelowMillimeters` (default 800)
  - `checkAfterSeconds` (default 0): extra wait before the empty-chair photo
  - `stallSeconds` (default 5): restart the sensor after this long without readings while someone is present
  - `logReadings` (default false): log every sensor reading
