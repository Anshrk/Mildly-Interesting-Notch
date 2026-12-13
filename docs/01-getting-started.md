# 01 Getting started

## What you need

- A Mac running macOS 14 (Sonoma) or later. The project builds with Xcode 27 on macOS 26. The deployment target is macOS 14.0, so avoid newer APIs unless you wrap them in `#available` checks (per-app volume needs 14.2, the microphone in recordings needs 15).
- **Xcode** from the App Store.
- **An Apple ID** added to Xcode. A free one is enough. It is used to sign the app (see below).
- Optional: [Homebrew](https://brew.sh) and the GitHub CLI (`brew install gh`) for releasing.

## First build

1. Clone the repository and open the project:

   ```bash
   git clone https://github.com/Anshrk/Mildly-Interesting-Notch.git
   cd Mildly-Interesting-Notch
   open boringNotch.xcodeproj
   ```

2. Wait for Xcode to resolve the Swift packages (the first time takes a few minutes).
3. **Set up signing**, which is the step people skip and then get confusing permission problems:
   - Xcode → Settings → Accounts: add your Apple ID.
   - On that account, click **Manage Certificates…**, press **+**, and choose **Apple Development**. A certificate appears in the list.
   - Click the project in the left sidebar (the blue icon at the top), then the target **`boringNotch`** → **Signing & Capabilities**. Tick **Automatically manage signing** and choose your Personal Team.
   - Do the same for the second target, **`BoringNotchXPCHelper`**. It is a separate target and needs its own Team.
   - Check the **Signing Certificate** field says "Development", not "Sign to Run Locally". If it says the latter, the app is signed ad-hoc and permissions will not stick. (An old project setting `CODE_SIGN_IDENTITY[sdk=macosx*] = "-"` caused this once. It has been removed. If it ever comes back, delete it.)
4. Choose the **boringNotch** scheme and **My Mac**, then press **⌘R**.

The app has no Dock icon. Look at the top of your screen: the notch hosts the interface, and there is a menu bar item too.

## Build from the terminal

```bash
xcodebuild -scheme boringNotch -destination 'platform=macOS' build
```

The first line of the result that matters is `** BUILD SUCCEEDED **`. Warnings from third-party packages are normal.

## First run: permissions

macOS asks for permissions the first time you use a feature that needs one. The full list and what each is for is in [05 Permissions and signing](05-permissions-and-signing.md). Several features are **off by default** and have to be switched on in Settings (Windows, Screenshots, Recording).

## A daily workflow

1. Make a branch: `git checkout -b my-change`.
2. Edit in Xcode.
3. Run with ⌘R. To stop, press the **Stop** button in Xcode. Do not use `pkill`; see "Stopping the app" below.
4. Try the feature. If something is wrong, read the logs (see [07 Troubleshooting](07-troubleshooting.md)).
5. Update the README checklist and the relevant doc.
6. Commit, then merge into `main` when it works.

## Stopping the app

Use Xcode's Stop button. The helper process is attached to Xcode's debugger while you run from Xcode, and it cannot be killed from the terminal (not even with `kill -9`). Stop in Xcode ends both processes properly. After changing helper code, always Stop and run again so the new helper starts.

## Where things live on disk

Because the app is sandboxed, its files are inside a container folder, not in the usual places.

| What | Where |
| --- | --- |
| Settings (all `Defaults` values) | `~/Library/Containers/mildlyinteresting.notch/Data/Library/Preferences/mildlyinteresting.notch.plist` |
| Notes | `~/Library/Containers/mildlyinteresting.notch/Data/Library/Application Support/boringNotch/Notes/` (one `.md` per note, plus `meta.json` for pins and favorites) |
| Clipboard history | `…/Application Support/boringNotch/Clipboard/` |
| Shelf files | `…/Application Support/boringNotch/Shelf/` |
| Screenshots (default) | `~/Pictures/Mildly Interesting Notch/Screenshots/` |
| Camera photos | `~/Pictures/Mildly Interesting Notch/` |
| Recordings (default) | `~/Movies/Mildly Interesting Notch/` |
| The built app (Xcode) | `~/Library/Developer/Xcode/DerivedData/boringNotch-*/Build/Products/Debug/` |
| Release build output | `build/` and `dist/` in the project (git-ignored) |

The data folders are still called `boringNotch` (not the new app name) on purpose, so existing notes, clipboard history and shelf files were not orphaned when the app was renamed.

## Useful commands

```bash
# Read the app's own log messages from the last 10 minutes
/usr/bin/log show --last 10m --info --style compact --predicate 'subsystem == "mildlyinteresting.notch"'

# Is the app (and its helper) running?
pgrep -fl "Mildly Interesting Notch"
```

Note the full path `/usr/bin/log`. In zsh, plain `log` is a shell built-in and does something else entirely.

To forget a permission and test the first-run flow again:

```bash
tccutil reset ScreenCapture mildlyinteresting.notch   # Screen Recording
tccutil reset Accessibility mildlyinteresting.notch
tccutil reset Microphone mildlyinteresting.notch
```

Then quit and reopen the app.
