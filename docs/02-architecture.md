# 02 Architecture

## The big picture: two programs

```
   ┌────────────────────────────── Mildly Interesting Notch.app ──────────────────────────────┐
   │                                                                                           │
   │   MAIN APP  (sandboxed)                       HELPER  (not sandboxed)                      │
   │   boringNotch target                          BoringNotchXPCHelper target                  │
   │                                                                                           │
   │   - all the user interface                    - controls other apps' windows               │
   │   - notch window, notes, settings             - per-app volume (Core Audio taps)           │
   │   - screenshots, recording, camera            - brightness, keyboard backlight             │
   │   - hotkeys, settings storage                 - presses ⌘V for clipboard paste             │
   │   - works out WHAT to do                      - holds the Accessibility permission         │
   │                                                                                           │
   │          XPCHelperClient  ───────── XPC ─────────►  BoringNotchXPCHelper                   │
   │                           ◄──── replies ─────────                                          │
   └───────────────────────────────────────────────────────────────────────────────────────────┘
```

**Why two programs?** The App Sandbox is a macOS security fence. A sandboxed app cannot move other apps' windows, read other processes, or tap other apps' audio. Turning the sandbox off for the whole app would work, but it would also move the app's data folder (notes, clipboard history and settings would stop being found) and it removes protection from everything. So the main app stays sandboxed and a small helper, which is not, does only the privileged work. The helper is an *XPC service*: a program inside the app bundle that macOS starts on demand when the app first talks to it.

The two sides share one file: the XPC **protocol** (`BoringNotchXPCHelperProtocol.swift`). It lists the calls the app can make. It exists in **two copies**, one per target, and they must stay identical. See [03 Recipes](03-recipes.md) for how to add a call.

## How the app starts

- `boringNotch/boringNotchApp.swift` has the SwiftUI entry point (`DynamicNotchApp`) and the `AppDelegate`.
- `AppDelegate.applicationDidFinishLaunching` does the setup: creates the notch window for each screen, starts managers (clipboard, window snapping, screenshots, recording), registers the global hotkeys, and connects the hooks that let a feature open the notch.
- `applicationWillTerminate` runs on quit. It saves pending notes and finishes any recording in progress, so the file is complete.

## The notch

The notch interface is one borderless window per screen, positioned at the top centre.

| Piece | File | Job |
| --- | --- | --- |
| The window | `components/Notch/BoringNotchSkyLightWindow.swift` | A panel that never takes keyboard focus and floats above everything. SkyLight is used so it can show above the lock screen. |
| The view model | `models/BoringViewModel.swift` | One per screen. Holds `notchState` (open or closed) and has `open()` and `close()`. |
| The coordinator | `BoringViewCoordinator.swift` | One for the whole app. Holds `currentView` (which tab is showing), sneak peeks (the small pop-ups), and the tab-switching animation. |
| The content | `ContentView.swift` | The SwiftUI view. It draws the notch shape and, when open, a `switch coordinator.currentView` choosing which tab to show. |
| The header | `components/Notch/BoringHeader.swift` | The row across the top when open: the tab bar on the left, the gear and battery on the right. |
| The tab bar | `components/Tabs/TabSelectionView.swift` | Draws the tab icons from a list called `tabs`. |

**Tabs** are values of the `NotchViews` enum (`enums/generic.swift`): `home`, `shelf`, `clipboard`, `camera`, `notes`, `mixer`, `screenshot`, `recording`. Some tabs are always there (home, shelf, clipboard, camera). Others appear only when a feature is switched on (notes, volume) or only while something is happening (screenshot while a capture is waiting, recording from the ready step until you press Done). That is decided in `tabs`, a computed list at the top of `TabSelectionView.swift`.

The notch window can **never become the key window** (`canBecomeKey` returns false in `BoringNotchSkyLightWindow`), which means it never receives keyboard input. That is deliberate (it must not steal typing from your app), and it is why the Screenshot tab cannot have keyboard shortcuts. It is also always drawn in the dark appearance, whatever the Mac's setting is.

An upstream setting, `hideFromScreenRecording`, makes the notch invisible to screen capture by setting the window's `sharingType` to none. Screen recording does not rely on it: the recording engine excludes all of this app's windows itself. Screenshots do not exclude them, so an open notch can appear in a screenshot of the top of the screen.

To open the notch from code, call `AppDelegate.openNotch(showing: .someTab)` (and `closeNotch()`). Features do not call the delegate directly. Instead they hold a closure that the delegate fills in at launch, for example `ScreenshotSession.shared.showInNotch`.

## Settings and state

- **User settings** use the [Defaults](https://github.com/sindresorhus/Defaults) library. Every setting is declared once in `models/Constants.swift` inside `extension Defaults.Keys`, grouped by `// MARK:` sections. Read one with `Defaults[.someKey]`. In a SwiftUI view, `@Default(.someKey) var x` gives a live binding.
- Some older settings use SwiftUI's `@AppStorage` (mainly in `BoringViewCoordinator.swift`). New code uses `Defaults`.
- **Live state** (what is happening right now, such as "a recording is running") lives in `@MainActor` classes that conform to `ObservableObject` with `@Published` properties. Views watch them with `@ObservedObject`. This is the same pattern throughout; once you have seen one manager you have seen them all.

## The manager pattern

Each feature has a **manager**: a singleton class (`Something.shared`) in `boringNotch/managers/` that owns the logic and state, kept out of the views. Views are thin: they show manager state and call manager methods.

Features that grab global hotkeys follow one more convention:

- `start()` registers the hotkey handlers once, then calls `applyEnabledState()`.
- `applyEnabledState()` enables or disables the shortcuts to match the feature's on/off setting, using `KeyboardShortcuts.enable` and `.disable`.
- **While a feature is off its hotkeys are released**, so other apps can use those key combinations.

This is how `WindowManager`, `ScreenshotManager` and `ScreenRecordingManager` work. Copy this shape for a new hotkey feature.

## Hotkeys

Global hotkeys use [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts). Names and default combinations are declared in `Shortcuts/ShortcutConstants.swift` (window actions are declared in `components/WindowManagement/WindowAction.swift`). A recorder control in Settings lets the user change a shortcut.

One trap: a default is saved the first time a name is created. Changing the default in code later does **not** change an installed copy. Use `KeyboardShortcuts.reset(names)` (the Settings pages have a "Restore Default Shortcuts" button that does this).

## The windows the app creates

| Window | Class and file | Notes |
| --- | --- | --- |
| The notch | `BoringNotchSkyLightWindow` | Never key. One per screen. |
| Notes | `FloatingNotesPanel` | Floating panel, joins all Spaces, can take keys when clicked. |
| Screenshot or recording picker | `OverlayPanel` inside `SelectionOverlay.swift` | One per screen, covers everything. It must cancel on Esc, right-click, or after 30 s of no input, because a stuck full-screen overlay is a bad failure. |
| Thumbnail, toast, pinned image | `components/Screenshot/ScreenshotWindows.swift` | Small non-activating floating panels. |
| Settings | `SettingsWindowController` | A normal window with a sidebar. |

## Folder map

```
boringNotch/
  boringNotchApp.swift        app entry and AppDelegate
  BoringViewCoordinator.swift current tab, sneak peeks
  ContentView.swift           the notch's main view (switches between tabs)
  boringNotch.entitlements    sandbox permissions
  Info.plist                  permission texts and Sparkle (disabled) keys
  components/                 SwiftUI views, one folder per feature
  managers/                   feature logic (singletons)
  models/                     Constants.swift (all settings keys), view models
  enums/generic.swift         NotchViews and other enums
  Shortcuts/                  hotkey names and defaults
  XPCHelperClient/            the app's side of the helper connection
  MediaControllers/           Apple Music, Spotify, system Now Playing
  observers/                  media-key interception, drag detection
  extensions/, helpers/, utils/   small utilities
BoringNotchXPCHelper/         the helper program (its own target)
scripts/release.sh            builds the release zip and writes the Homebrew cask
packaging/homebrew-tap/       the cask file (copied into the tap repository)
docs/                         these documents
```

## Dependencies (Swift packages)

| Package | Used for |
| --- | --- |
| [Defaults](https://github.com/sindresorhus/Defaults) | All settings storage |
| [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) | Global hotkeys and the recorder control |
| [AsyncXPCConnection](https://github.com/ChimeHQ/AsyncXPCConnection) | Calling the helper with `async/await` |
| [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) | Showing the notch above the lock screen |
| [MacroVisionKit](https://github.com/TheBoredTeam/MacroVisionKit) | Detecting full-screen media |
| [Lottie](https://github.com/airbnb/lottie-spm) | Animations (the music visualizer) |
| [Pow](https://github.com/EmergeTools/Pow) | Visual effects |
| [swiftui-introspect](https://github.com/siteline/swiftui-introspect) | Reaching AppKit views from SwiftUI |
| [LaunchAtLogin-Modern](https://github.com/sindresorhus/LaunchAtLogin-Modern) | The "open at login" setting |
| [swift-collections](https://github.com/apple/swift-collections) | Data structures |
| [Sparkle](https://github.com/sparkle-project/Sparkle) | Auto-updates (inherited; turned off in `Info.plist`; do not enable it) |

The Now Playing support also uses the `mediaremote-adapter` folder in the repository (a vendored helper script and framework, from [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)).
