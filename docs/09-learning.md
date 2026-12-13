# 09 Learning

What you need to understand to work on this app comfortably, in the order it helps, with links to the official sources. You do not need all of it. If you can read a SwiftUI view and follow a class, you can already change most things here.

## Swift, in the parts this code uses

Read the official [Swift book](https://docs.swift.org/swift-book/) at least up to **Functions, Closures, Structures and Classes, Enumerations, Protocols, Optionals and Error handling**. Then these, which appear all over this project:

- **`async` / `await` and `Task`:** code that waits without blocking. `await` marks a pause. `Task { … }` starts work. Most of the manager code is like this.
- **`@MainActor`:** "this runs on the main thread". All UI code and the managers are main-actor. Calling one from background code needs `await` or `Task { @MainActor in … }`.
- **`weak self`:** `[weak self]` in a closure stops it from keeping the object alive forever. A missing `weak`/`unowned` caused the overlay crash described in [04](04-features.md#screenshots).
- **Optionals** (`String?`) are everywhere. `guard let x = y else { return }` is the usual "stop if missing" pattern.

## SwiftUI

SwiftUI builds screens from small *views* that describe what to show for the current data. Learn: views and modifiers (`.padding()`, `.background()`), `@State` (a view's own value), `@Binding` (a value owned elsewhere), `@ObservedObject` (watch an object's `@Published` values), `@Environment`. Start with Apple's [SwiftUI tutorials](https://developer.apple.com/tutorials/swiftui) and the [SwiftUI documentation](https://developer.apple.com/documentation/swiftui).

In this project: a settings page is the best place to start. Open `components/Mixer/MixerSettings.swift`; it is 30 lines.

## AppKit, the older macOS UI framework

Parts of the app (windows, the notes text editor, the picker overlays, the hotkeys) use AppKit directly because SwiftUI cannot do them. You will meet `NSWindow` and `NSPanel` (windows), `NSView`, `NSTextView` (text editing), `NSPasteboard` (the clipboard), `NSWorkspace` (apps, files, Finder), `NSEvent`. [AppKit documentation](https://developer.apple.com/documentation/appkit). The bridge from SwiftUI to AppKit is `NSViewRepresentable` (see `MarkdownEditor.swift`) and `NSHostingView` (a SwiftUI view inside an AppKit window).

## The system frameworks behind the features

| Feature | Framework | Learn from |
| --- | --- | --- |
| Screenshots, recording | ScreenCaptureKit | [documentation](https://developer.apple.com/documentation/screencapturekit) |
| Writing video files | AVFoundation (`AVAssetWriter`) | [documentation](https://developer.apple.com/documentation/avfoundation) |
| Reading text in images | Vision | [documentation](https://developer.apple.com/documentation/vision) |
| Per-app volume | Core Audio (process taps, aggregate devices) | [documentation](https://developer.apple.com/documentation/coreaudio) |
| Moving other apps' windows | The Accessibility API (`AXUIElement`) | [documentation](https://developer.apple.com/documentation/applicationservices) |
| Camera | AVFoundation capture | same as above |
| Talking to the helper | XPC | [documentation](https://developer.apple.com/documentation/xpc) |
| Settings | Defaults (a package) | [github.com/sindresorhus/Defaults](https://github.com/sindresorhus/Defaults) |
| Hotkeys | KeyboardShortcuts (a package) | [github.com/sindresorhus/KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) |

## macOS concepts that explain surprises

- **The App Sandbox:** a fence around the app. It limits files, other apps and hardware unless an *entitlement* allows it. [05](05-permissions-and-signing.md).
- **TCC** ("Transparency, Consent and Control"): the system that stores your permission choices. Its database is what `tccutil` resets.
- **Code signing:** the certificate that proves who built an app. Permissions are remembered per signature.
- **Notarization and Gatekeeper:** Apple's scan for apps distributed outside the App Store, and the check that blocks apps without it. [06](06-releasing.md).
- **Spaces and window levels:** every window has a *level* (how far in front it is) and a *collection behavior* (which Spaces it appears on). That is how the notes panel floats above full-screen apps.
- **Run loop and event taps:** macOS delivers input events through run loops. An *event tap* intercepts them and must be quick, or macOS switches it off (this broke the media keys once).
- **Two coordinate systems:** AppKit's y axis goes up from the bottom; Accessibility's and many other APIs go down from the top. Convert at the boundary and nowhere else.

## Reading other people's code

These do things this project does, and are good to read:

- [Rectangle](https://github.com/rxhanson/Rectangle): window snapping, the model for `WindowAction`.
- [Boring Notch](https://github.com/TheBoredTeam/boring.notch): where the notch code came from (GPL-3.0).
- [AudioCap](https://github.com/insidegui/AudioCap): a worked example of Core Audio process taps.
- [Maccy](https://github.com/p0deje/Maccy): a clipboard manager, for the planned clipboard upgrade.
- Homebrew's [Cask Cookbook](https://docs.brew.sh/Cask-Cookbook): how casks work.

## A few words from this project

| Word | Meaning here |
| --- | --- |
| **Notch** | The black shape at the top of the screen that the app draws, with or without a hardware notch |
| **Tab** | One of the views the open notch can show (Home, Shelf, Notes, ...) |
| **Helper** | The unsandboxed `BoringNotchXPCHelper` program inside the app |
| **Tap** | A Core Audio *process tap* (captures one app's audio) |
| **Heartbeat** | The 5-second recording log line |
| **Built** | In the README: the code is written and compiles, but you have not confirmed it by hand |

## Licensing

The project is GPL-3.0, inherited from Boring Notch. In short: you may use and change it, but if you distribute it you must keep the license, keep the credit to the original authors, and make your changes' source available under the same license. Keep `LICENSE`, `THIRD_PARTY_LICENSES` and the credit line in the README.
