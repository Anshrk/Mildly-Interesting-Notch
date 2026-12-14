# 05 Permissions and signing

macOS permissions are the most common source of "it does nothing" bugs in this project. This page explains how they work here, so you can tell a permission problem from a code problem.

## Signing: the rule that decides everything

macOS remembers a permission (Accessibility, Screen Recording, Microphone and the rest) against the app's **code signature**: its bundle id plus the certificate that signed it.

- An **ad-hoc** signature ("Sign to Run Locally") is different on every build, so macOS treats each rebuild as a new app and forgets the permission. This is why permissions kept disappearing early on.
- A **real certificate** (even the free Apple Development one) gives every build the same identity, so permissions survive rebuilds.

So: sign **both targets** (`boringNotch` and `BoringNotchXPCHelper`) with your Team. Check it worked:

```bash
APP="$HOME/Library/Developer/Xcode/DerivedData/boringNotch-<hash>/Build/Products/Debug/Mildly Interesting Notch.app"
codesign -dv --verbose=2 "$APP" 2>&1 | grep -E "Identifier=|Authority=Apple Dev|TeamIdentifier"
codesign -dv --verbose=2 "$APP/Contents/XPCServices/BoringNotchXPCHelper.xpc" 2>&1 | grep -E "Authority=Apple Dev|TeamIdentifier"
```

Both should show an `Apple Development` authority and a Team Identifier. `Signature=adhoc` or `TeamIdentifier=not set` means unsigned.

**If you ever change the certificate or the bundle id,** every permission resets once. That is expected. Remove the old entries in System Settings and grant them again.

## The permissions this app uses

| Permission | Granted to | Needed for | Where you grant it |
| --- | --- | --- | --- |
| Accessibility | the app (the helper does the work) | Window snapping, replacing the volume/brightness HUD, pasting from clipboard history | System Settings → Privacy & Security → Accessibility |
| Screen Recording | the app | Screenshots, screen recording | Privacy & Security → Screen & System Audio Recording. **Quit and reopen the app after allowing.** |
| System Audio Recording | the app | Per-app volume | Privacy & Security → Screen & System Audio Recording → System Audio Recording Only. macOS asks the first time you move an app's slider. |
| Microphone | the app | Recording your voice | Privacy & Security → Microphone. Asked when you first turn the mic on in the recording's Ready panel. |
| Camera | the app | The mirror, photos | Asked on first use. |
| Calendars, Reminders | the app | The calendar view | Asked on first use. |

The Accessibility request is made by the helper, but macOS shows it under the app's name, because the helper runs on the app's behalf.

## The sandbox and entitlements

The main app is sandboxed. `boringNotch/boringNotch.entitlements` is the list of exceptions:

| Entitlement | Why |
| --- | --- |
| `app-sandbox` | The sandbox itself (on) |
| `device.camera` | The camera tab |
| `device.audio-input` | Microphone in recordings |
| `assets.pictures.read-write` | Saving screenshots and camera photos to Pictures |
| `assets.movies.read-write` | Saving recordings to Movies |
| `files.user-selected.read-write` and `files.bookmarks.*` | Folders you choose (screenshots, recordings), remembered across launches |
| `personal-information.calendars` | Calendar and reminders |
| `automation.apple-events` and `temporary-exception.apple-events` | Controlling Spotify (`com.spotify.client`) and Apple Music (`com.apple.Music`) |
| `temporary-exception.mach-lookup.global-name` | Inherited from upstream: two entries (`<bundle id>-spks`, `<bundle id>-spki`) that Sparkle's sandboxed updater needs. Unused here because the updater is disabled. |

`com.apple.security.network.client` is present for **one** reason: the opt-in update check (`UpdateChecker`), which asks GitHub's public releases API for the latest version number. It is off by default and only ever sends a plain request (GitHub sees the IP address). Do not add network features beyond that without updating the README's offline wording, and do not turn Sparkle (the updater) back on.

The helper's entitlements file sets `app-sandbox` to **false**. That is the whole reason it exists.

### Usage descriptions (the text in permission prompts)

A permission prompt only appears if the app's `Info.plist` contains the matching text key. Missing key means no prompt, no error, and a feature that quietly does not work.

- `boringNotch/Info.plist` has `NSMicrophoneUsageDescription`, `NSAudioCaptureUsageDescription`, `NSCalendarsFullAccessUsageDescription`, `NSRemindersFullAccessUsageDescription`.
- The camera, calendar (older) and Apple Events texts are set as *build settings* (`INFOPLIST_KEY_…`).
- **Build-setting keys only work for keys Xcode knows.** `NSAudioCaptureUsageDescription` is not one, and as a build setting it was silently dropped, so macOS never asked. Always put new keys in `Info.plist` and verify them in the built app:

  ```bash
  plutil -p "$APP/Contents/Info.plist" | grep -i usage
  ```

- `BoringNotchXPCHelper/Info.plist` also has `NSAudioCaptureUsageDescription`, because the helper creates the audio taps.

## How to test a permission problem

1. Look at the permission in System Settings. Is the app listed, and switched on?
2. Is it the *current* build? An old ad-hoc entry for the same app name can be listed but stale. Remove it with the **−** button and grant again.
3. Reset it and ask again from scratch:

   ```bash
   tccutil reset Accessibility mildlyinteresting.notch
   tccutil reset ScreenCapture mildlyinteresting.notch
   tccutil reset Microphone mildlyinteresting.notch
   ```

4. Quit and reopen the app. Screen Recording in particular does not apply until you do.
5. You can read what macOS recorded (your own login's database; no special access needed):

   ```bash
   sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" \
     "select service, client, auth_value from access where client like '%mildlyinteresting%';"
   ```

   `auth_value` 2 means allowed. No row means macOS was never asked (or the key is missing from the plist). Note that Screen Recording does not appear here on recent macOS versions; check System Settings instead.

## Free signing limits

The free Apple Development certificate lets you build and run on **your own Mac**. It cannot **notarize** an app. Notarization (Apple's automated scan, needed to open the app with no warning on other people's Macs) requires the paid Apple Developer Program ($99 per year). Without it, a downloaded copy is blocked by Gatekeeper until the user allows it once; see [06 Releasing](06-releasing.md).
