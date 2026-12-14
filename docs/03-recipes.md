# 03 Recipes

Step-by-step guides for the changes you will make most. Each one names the real files. Read [02 Architecture](02-architecture.md) first if a word here is unfamiliar.

## Add a new Swift file to the project

The main app's folders are ordinary Xcode groups, so a file that exists on disk is **not built** until Xcode knows about it. The symptom of forgetting is a build error "cannot find 'X' in scope".

- **In Xcode:** right-click the folder in the left sidebar → **New File from Template…** → Swift File. Xcode registers it. Make sure the box for the `boringNotch` target is ticked. Do this and you never think about it again.
- **Helper code:** the `BoringNotchXPCHelper` folder is different. It is a "synchronized" folder, so any file you put there is picked up automatically, for the helper target only.
- If you create a file outside Xcode (in a terminal or another editor), drag it into the right group in Xcode afterwards, with the `boringNotch` target ticked.

## Add a setting

1. Declare the key in `boringNotch/models/Constants.swift`, inside `extension Defaults.Keys`, in the section for your feature:

   ```swift
   // MARK: My feature
   static let myFeatureEnabled = Key<Bool>("myFeatureEnabled", default: false)
   static let myFeatureSize = Key<Double>("myFeatureSize", default: 14)
   ```

2. Read it anywhere: `Defaults[.myFeatureEnabled]`.
3. Show it in a settings view with a live binding:

   ```swift
   @Default(.myFeatureEnabled) private var enabled
   // in the body:
   Toggle("Enable my feature", isOn: $enabled)
   ```

Settings are stored in the app's preferences file (see [01 Getting started](01-getting-started.md)). A key you never changed is not in the file; the default in code applies. Changing a default in code only affects people who never changed that setting.

## Add a Settings page

1. Make a SwiftUI view for the page (copy `components/Mixer/MixerSettings.swift`; it is short).
2. In `components/Settings/SettingsView.swift` there are **two** places to edit:
   - the sidebar: add `NavigationLink(value: "Mine") { Label("Mine", systemImage: "star") }`;
   - the `switch selectedTab`: add `case "Mine": MySettings()`.

## Add a global hotkey

1. Declare the name and default in `boringNotch/Shortcuts/ShortcutConstants.swift`:

   ```swift
   static let myAction = Self("myAction", default: .init(.k, modifiers: [.control, .option, .shift]))
   ```

2. Register the handler once, at startup (see how `start()` does it in `ScreenshotManager.swift`):

   ```swift
   KeyboardShortcuts.onKeyDown(for: .myAction) { [weak self] in self?.run() }
   ```

3. Let the user change it: `KeyboardShortcuts.Recorder("My action:", name: .myAction)` in the settings view.
4. If the feature has an on/off switch, release the keys while it is off. Copy `applyEnabledState()` from `ScreenshotManager.swift`, and call it from `.onChange(of: enabled)` in the settings view.

Remember the trap: an installed app keeps the old default. Use the "Restore Default Shortcuts" button pattern (`KeyboardShortcuts.reset`) while developing. Pick combinations that do not clash with macOS or other apps; modifiers like ⌃⌥⇧ are safest.

## Add a notch tab

1. Add a case to `NotchViews` in `boringNotch/enums/generic.swift`.
2. In `boringNotch/ContentView.swift`, add the case to the `switch coordinator.currentView` (the cases are listed together, search for `.mixer`):

   ```swift
   case .myTab:
       MyTabView()
           .transition(tabSlide)
   ```

3. Add the tab to the list in `boringNotch/components/Tabs/TabSelectionView.swift`, in the `tabs` variable. Permanent tabs go in the initial array. A tab that appears only sometimes is appended (or `insert(..., at: 0)` to put it first) under an `if`. If the condition depends on something that changes, also observe it in `TabSelectionView` (the `currentTabs` property reads the values so the row redraws). Copy how `screenshot` and `recording` do it.
4. Write the view. Keep it small: the notch has little height (about the height of five or six list rows). Copy `components/Mixer/MixerView.swift` for a simple list.
5. To open the notch on your tab from code, give your manager a closure like `var showInNotch: (() -> Void)?`, then set it in `AppDelegate.applicationDidFinishLaunching` to `{ [weak self] in self?.openNotch(showing: .myTab) }`.

**Width warning:** the tab icons share the space to the left of the camera cutout. With more than about six, the last one slides under the cutout. `TabSelectionView` shrinks the spacing as the count grows, and a short-lived tab goes first so it is never the one hidden. If you add permanent tabs, test on a real notched screen.

## Add a feature with a manager

Copy this shape. It is what `ScreenshotManager` and `ScreenRecordingManager` use.

```swift
@MainActor
final class MyManager: ObservableObject {
    static let shared = MyManager()
    private var registered = false
    private init() {}

    func start() {                       // call once from AppDelegate.applicationDidFinishLaunching
        if !registered {
            registered = true
            KeyboardShortcuts.onKeyDown(for: .myAction) { [weak self] in self?.run() }
        }
        applyEnabledState()
    }

    func applyEnabledState() {           // keys are released while the feature is off
        guard registered else { return }
        if Defaults[.myFeatureEnabled] { KeyboardShortcuts.enable(.myAction) }
        else { KeyboardShortcuts.disable(.myAction) }
    }

    func run() { guard Defaults[.myFeatureEnabled] else { return }; /* ... */ }
}
```

The definition of done for a feature (also in the README): it builds, it has a switch in Settings, it does nothing while off (no polling, no windows), it explains a missing permission instead of failing silently, it does not break the existing notch, and the README checklist is updated.

## Do something the sandbox forbids (add a helper call)

Use this for anything that touches other apps or processes. The three places to edit:

1. **The protocol, in both copies.** Edit `BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift`, then copy it over the other one so they are identical:

   ```bash
   cp BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift boringNotch/XPCHelperClient/BoringNotchXPCHelperProtocol.swift
   diff BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift boringNotch/XPCHelperClient/BoringNotchXPCHelperProtocol.swift   # prints nothing
   ```

   Add the method with a reply closure: `func doThing(arg: Int32, with reply: @escaping (Bool) -> Void)`. Arguments and replies must be simple types (numbers, strings, `Data`, arrays of `NSNumber`). To send a struct, make it `Codable` (defined in the protocol file so both sides see it) and send it as JSON `Data`, as `MixerSnapshot` does.

2. **The helper side.** In a file under `BoringNotchXPCHelper/`, add the method on the helper class:

   ```swift
   extension BoringNotchXPCHelper {
       @objc func doThing(arg: Int32, with reply: @escaping (Bool) -> Void) { reply(true) }
   }
   ```

3. **The app side.** In `boringNotch/XPCHelperClient/XPCHelperClient.swift`, add an async wrapper. Copy the shape of `setAppVolume`, which is short:

   ```swift
   nonisolated func doThing(arg: Int32) async -> Bool {
       do {
           let service = await MainActor.run { ensureRemoteService() }
           return try await service.withContinuation { service, continuation in
               service.doThing(arg: arg) { ok in continuation.resume(returning: ok) }
           }
       } catch { return false }
   }
   ```

After changing helper code, **Stop in Xcode and run again**, or the old helper keeps running. The helper needs the Accessibility permission for anything that uses the Accessibility API (the app reports it for the helper, see [05](05-permissions-and-signing.md)).

## Add a permission text or an entitlement

- **Usage descriptions** (the sentence macOS shows in the permission prompt) must be real keys in `boringNotch/Info.plist`. Putting `INFOPLIST_KEY_NSAudioCaptureUsageDescription` in the build settings **silently does nothing**: Xcode only generates keys it knows about, and it ignored that one. This cost hours once. The camera key works as a build setting; microphone and audio capture are in the plist file. After editing, check the built app: `plutil -p "…/Mildly Interesting Notch.app/Contents/Info.plist" | grep -i usage`.
- If the **helper** triggers a prompt, the same text may be needed in `BoringNotchXPCHelper/Info.plist`. Both currently contain the audio capture one.
- **Entitlements** (sandbox exceptions) are in `boringNotch/boringNotch.entitlements`. The ones in use are listed in [05](05-permissions-and-signing.md). Add one only when a feature fails with a sandbox error.

## Write to disk

- The app's own data goes in Application Support, in the folder the other features use: see `FloatingNotesManager.swift` (`boringNotch/Notes`). Do not rename that `boringNotch` folder, or existing data is lost.
- Pictures and Movies need the matching entitlements and use the **real** home folder (the sandbox hides it from `FileManager`). Copy `ScreenshotStore.defaultFolder`, which finds it with `getpwuid`.
- A folder the user picks must be remembered with a *security-scoped bookmark*, or access is lost on the next launch. Copy `ScreenshotStore.chooseFolder()` and `save(_:)`.

## Log something

```swift
import os
private let log = Logger(subsystem: "mildlyinteresting.notch", category: "myfeature")
log.notice("started, size \(width, privacy: .public)")
```

Values are hidden as `<private>` unless you write `privacy: .public`. Read the log with:

```bash
/usr/bin/log show --last 5m --info --style compact --predicate 'subsystem == "mildlyinteresting.notch" AND category == "myfeature"'
```

Log what you will need *when it fails*. The recording engine prints a heartbeat every 5 seconds (frames written, audio written, timing problems), and that is what found the bugs described in [07](07-troubleshooting.md).

## Change what the app is called

The visible name is `PRODUCT_NAME` and `INFOPLIST_KEY_CFBundleName` / `CFBundleDisplayName` in the project's build settings for the `boringNotch` target. The bundle id is `PRODUCT_BUNDLE_IDENTIFIER` (`mildlyinteresting.notch`, and `…notch.BoringNotchXPCHelper` for the helper). The helper's service name is also written in code (`XPCHelperClient.swift` and the protocol file's comment); keep it equal to the helper's bundle id. **Changing the bundle id resets every permission**, and changing the data folder name loses user data.

## Run the tests

There is a unit-test target, `boringNotchTests`, in `boringNotchTests/`. It covers the logic that needs no windows, permissions or helper: window snapping geometry (`WindowActionTests`), the live Markdown styler and code highlighter (`MarkdownStylerTests`, `SyntaxHighlighterTests`), the note model's titles and counts (`FloatingNoteTests`), clipboard history items and saving (`ClipboardItemTests`) and the clipboard manager on a private pasteboard, so copying and pasting files, text and images never touches your real clipboard (`ClipboardManagerTests`), the default save folders (`StoreLocationTests`) the settings defaults that were chosen on purpose (`SettingsDefaultsTests`), the recording engine's audio rules using synthetic buffers (`RecordingAudioTests`) and the screenshot area conversion, PNG encoding, colour text and OCR (`ScreenshotTests`).

```bash
xcodebuild test -scheme boringNotchTests -destination 'platform=macOS'
```

Or in Xcode, pick the `boringNotchTests` scheme and press ⌘U. The tests run inside the app (it launches briefly), so they do not need any special permission.

Not covered, because they need real hardware or macOS permissions: recording, screenshots, the volume mixer, camera and the XPC helper. Check those by hand and tick them off in the README. To add a test file, put it in `boringNotchTests/` and register it in the Xcode project (see the note on new files above), then use `@testable import Mildly_Interesting_Notch`.

## Make a demo GIF

For the website (`site/`) and the README. Record the screen with ⌘⇧5, then:

```bash
scripts/make-gif.sh "Screen Recording ....mov" --sheet                       # look at the video first
scripts/make-gif.sh "Screen Recording ....mov" --start 2 --duration 8 \
    --out site/images/recording.gif                                          # crop to the notch and convert
```

`--sheet` writes a picture with one frame every 2 seconds, so you can choose where to start and how long to keep. `--crop notch` (the default) cuts out the open notch at the top centre; use `--crop none` for the whole screen (window snapping) or `--crop W:H:X:Y` for a region in pixels. Keep GIFs under about 1 MB: use `--width 640`, `--fps 10` or a shorter `--duration`. Needs `ffmpeg` (`brew install ffmpeg`). Look at every frame for anything personal before you publish a GIF.
