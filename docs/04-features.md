# 04 Features

One section per feature: what it does, which files hold it, how it works, its settings, and what to watch out for. The features added in this project come first and are covered in depth. The inherited ones (from Boring Notch) are covered more briefly, and where this doc says "not read in detail", read the files named before changing them.

| Feature | Status | Settings page |
| --- | --- | --- |
| [Floating notes](#floating-notes) | Built | Notes |
| [Window management](#window-management) | Built, off by default | Windows |
| [Screenshots](#screenshots) | Built, off by default | Screenshots |
| [Screen recording](#screen-recording) | Built, off by default | Recording |
| [Volume mixer](#volume-mixer) | Built | Volume |
| [Camera](#camera) | Built | (camera tab) |
| [Clipboard history](#clipboard-history) | Inherited, basic | none |
| [HUD replacement](#hud-replacement) | Inherited | HUDs |
| [Music, shelf, calendar, battery](#other-inherited-features) | Inherited | various |

---

## Floating notes

**What:** a scratchpad window that floats above other windows (⌥⌘N). Live Markdown, clickable checklists, code blocks, search, pinning, favorites, export, AirDrop, and a Notes tab in the notch.

**Files:**
- `managers/FloatingNotesManager.swift`: notes list, files on disk, search, pin/favorite, export, AirDrop, the panel's show/hide.
- `components/FloatingNotes/FloatingNotesPanel.swift`: the window itself.
- `FloatingNotesView.swift`: the window's contents (sidebar, editor, footer).
- `MarkdownEditor.swift`: an `NSTextView` wrapper (the editor).
- `MarkdownStyler.swift` and `SyntaxHighlighter.swift`: live formatting.
- `NotesNotchView.swift`: the Notes tab. `NotesSettings.swift`: settings. `NotesTutorial.swift`: the tutorial note's text.

**How it works:**
- **Storage:** each note is one plain file `Notes/<uuid>.md` in the app's Application Support folder. Pinned and favorite flags live in `Notes/meta.json` beside them, so the Markdown files stay clean. There is no database. The first note on a fresh install is the tutorial.
- **Saving:** edits are saved 500 ms after you stop typing, and immediately when the window hides or the app quits (`flushPendingSaves`).
- **The editor** is an `NSTextView` in TextKit 1, not SwiftUI's `TextEditor`, because styling individual ranges needs the text storage. On every change `MarkdownStyler.apply` resets the attributes of the whole text and re-applies them (headings, bold, italic, inline code, links, quotes, bullets, checklist boxes). It **only changes attributes, never characters**, so the file stays plain Markdown and the markers (`**`) stay visible but dimmed. Notes are small, so restyling everything each time is fast enough.
- **Checklists:** a line matching `- [ ]` or `- [x]`. Clicking the box (`NoteTextView.mouseDown`) flips the character. Return on a list line starts the next item; Return on an empty item ends the list (`Coordinator.textView(_:doCommandBy:)`).
- **Code blocks:** lines between ``` fences get a monospaced font and are colored by `SyntaxHighlighter`, one line at a time. It does not track strings or comments across lines, so multi-line ones are not highlighted correctly.
- **Search:** a case-insensitive substring test over the whole text of every note. Pinned notes sort first, then newest.
- **Window:** a non-activating panel (it does not steal focus from the app you were using until you click into it), joins all Spaces, works over full-screen apps. Esc hides it. The panel is always dark; the background is solid black by default with a button in the footer to switch to a frosted one.
- **AirDrop and Export** write the note to a file with a name you can edit (default: the first line plus the default extension from Settings). AirDrop uses `NSSharingService(named: .sendViaAirDrop)`.

**Settings keys:** `floatingNotes*` in `Constants.swift` (enabled, show tab, opacity, font size, monospaced, auto-size, sidebar visible, transparent, default extension). Hotkey: `toggleFloatingNotes` (⌥⌘N).

**Watch out for:**
- The tutorial text is a Swift *raw string* (`#"""…"""#`). Inside it a backslash is literal and `\#( )` is how you would interpolate. Keep that in mind when editing.
- Do not rename the `boringNotch/Notes` data folder.
- Pasting is forced to plain text (`NoteTextView.paste`).
- Not built: copy as rich text, Markdown preview, click-through, true multi-line highlighting.

---

## Window management

**What:** Rectangle-style snapping with keyboard shortcuts: halves, quarters, thirds, two-thirds, maximize, almost maximize, maximize height, center, larger, smaller, next/previous display, and restore. Off by default (Settings → Windows).

**Files:**
- `components/WindowManagement/WindowAction.swift`: every action, its default shortcut (Rectangle's: mostly ⌃⌥ with arrows or letters), and which part of the screen it fills.
- `managers/WindowManager.swift`: works out the target rectangle and applies gaps.
- `BoringNotchXPCHelper/WindowControl.swift`: reads and moves the window through the Accessibility API.
- `components/WindowManagement/WindowSettings.swift`.

**How it works:**
1. A hotkey calls `WindowManager.run(action)`.
2. The **main app** asks macOS which app is in front (`NSWorkspace.frontmostApplication`) and sends its process id to the helper.
3. The **helper** finds that app's focused window with the Accessibility API and returns its frame. (The main app cannot do this itself because it is sandboxed.)
4. The main app picks the screen the window mostly sits on, uses that screen's `visibleFrame` (so the menu bar and Dock are avoided), and works out the new frame. Gaps: half a gap between neighbors, a full gap at screen edges.
5. The helper sets the frame (position, size, position again: resizing can nudge the window at an edge).
6. If the window has a minimum size and ended up hanging off the screen, the main app nudges it back inside.

**Two coordinate systems.** AppKit puts the origin at the *bottom-left* of the primary display, with y going up. The Accessibility API puts it at the *top-left*, with y going down. `WindowManager` does all layout in AppKit space and converts at the boundary (`appKitRect(fromAX:)` and `axRect(fromAppKit:)`). Most window-manager bugs are here, especially with a second display above or below the first. Multi-display behavior has **not been tested**.

**Restore** remembers the window's frame from before the first snap, per window, and forgets it if you move the window yourself. **Repeat left or right half** cycles half, two thirds, one third, if the setting is on.

**Settings keys:** `windowManagementEnabled`, `windowGap`, `windowCycleSizes`, `windowIgnoredApps` (bundle identifiers). Shortcut names are `window.<action>`.

**Watch out for:**
- **The main app must send the process id.** An earlier version asked the helper "which app is focused?" and it failed with Accessibility error `-25204` in a background service. The pid-from-the-app design fixed it. Do not move that decision back into the helper.
- Needs the Accessibility permission, which belongs to the helper but is shown under the app's name (see [05](05-permissions-and-signing.md)).
- If another app (Rectangle, Raycast) holds the same shortcut, yours silently does nothing.
- Full-screen windows are skipped on purpose.

---

## Screenshots

**What:** capture an area, the full screen, or a window; copy text (OCR); pick a color. After a capture, the notch opens a **Screenshot tab** where you choose what to do. Off by default.

**Files:**
- `managers/ScreenshotManager.swift`: the capture modes and the capture itself (ScreenCaptureKit), OCR (Vision), color picker (`NSColorSampler`).
- `components/Screenshot/SelectionOverlay.swift`: the dimmed picker on every screen.
- `managers/ScreenshotSession.swift`: the capture waiting for your choice, and the actions (copy, save, pin, copy text, AirDrop).
- `components/Screenshot/ScreenshotActionsView.swift`: the tab. `ScreenshotWindows.swift`: thumbnail, pinned image, small messages. `managers/ScreenshotStore.swift`: where files go.

**How it works:**
- **Shortcuts** (defaults): area ⌘⇧2, full screen ⌘⇧1, copy text ⌃⌥⌘O, window ⌃⌥⇧W, color ⌃⌥⇧C.
- **Picking:** `SelectionOverlay` shows one borderless panel per screen. Drag selects an area, Space switches to picking a window (using `CGWindowListCopyWindowInfo` to find the window under the mouse), Esc or right-click cancels. It also cancels itself after 30 seconds of no input, as a safety net.
- **Capturing:** `SCScreenshotManager.captureImage` with an `SCContentFilter` for the display (area and full screen) or for the one window. The area is passed as `sourceRect` in points, relative to the display, with the origin at the top-left. The output size is the area in points times the screen's scale factor, so retina screens give full resolution.
- **After capture** the PNG is encoded with ImageIO, and `ScreenshotSession.present` stores the capture and opens the notch on the Screenshot tab. **Nothing is copied or saved until you click** (the optional automatic copy and save settings are off by default). The capture lives only in memory until you act, and is dropped after 10 minutes or when you press Discard or take another.
- The OCR and color shortcuts copy to the clipboard right away, because that is their whole purpose.

**Settings keys:** `screenshot*` in `Constants.swift`, including `screenshotPresentation` (`"notch"`, `"thumbnail"`, or `"none"`).

**Watch out for:**
- Needs **Screen Recording** permission. After allowing it, the app must be quit and reopened.
- The Screenshot tab sits first in the row while it exists, so it is never pushed under the camera cutout.
- The overlay once crashed the app: it held its controller with an `unowned` reference and a mouse-move event arrived after the controller was freed. It now uses a weak reference and keeps its windows alive one extra run-loop turn after closing. Preserve that pattern for any overlay.
- The notch cannot take keyboard focus, so the tab has no keyboard shortcuts.
- Screenshots do not exclude this app's own windows, so an open notch can appear in a capture of the top of the screen.
- Not built: the annotation editor, pixel ruler, backdrop, scrolling capture.

---

## Screen recording

**What:** record an area, a window or the full screen to an MP4 with system audio and an optional microphone track. Off by default (Settings → Recording).

**Files:**
- `managers/ScreenRecordingManager.swift`: the flow and state.
- `managers/RecordingEngine.swift`: ScreenCaptureKit stream plus `AVAssetWriter`.
- `managers/RecordingStore.swift`: file names and folders.
- `components/Recording/RecordingTabView.swift` (the notch tab) and `RecordingSettings.swift`.

**The flow** (states are an enum in `ScreenRecordingManager`):
1. ⌃⌥⇧R (area or window) or ⌃⌥⇧G (full screen) → the same picker as screenshots → the notch opens a **Ready** panel showing what will be recorded, with Mic and System audio switches and Start/Cancel.
2. **Start** (or pressing the shortcut again) → the notch **closes**, an optional countdown runs, and recording begins. The notch stays closed while recording. If you open it, the tab shows the timer, a live Mic button and Stop.
3. Pressing the shortcut again stops. The notch opens on the result: Show in Finder, Open, Done.

**How the engine works:** `RecordingEngine` creates an `SCStream` (filter excluding this app's own windows), receives video, system audio and microphone buffers on one serial queue, and appends them to an `AVAssetWriter` writing H.264 video and AAC audio to an MP4. The video input and each audio input are separate tracks. Only frames with `SCFrameStatus.complete` are written (ScreenCaptureKit also sends idle frames when nothing on screen changed, so a still screen writes few frames; that is normal).

**The microphone** (macOS 15 or later, because ScreenCaptureKit only delivers microphone audio from 15):
- The mic is a **separate audio track**. It is recorded only if macOS has granted microphone access when the recording starts (you grant it from the Ready panel's Mic switch).
- Switching it **off** while recording does not stop the stream. The track keeps being written **as silence** (`silence(_:)` zeroes each buffer). This is deliberate: when the microphone's samples were *dropped* instead, the track had a hole in the middle and the file writer failed to finish the file. A consequence: while a recording that has a microphone track is running, macOS may show its microphone indicator even when the mic is muted.
- Switching it **on** for the first time during a recording tells the stream to start capturing it.

**Safeguards in the engine:** audio buffers are re-timed so they join exactly end to end (a small jitter is moved into place; a bigger overlap is dropped); a video frame that goes back in time is skipped; if the writer fails, recording stops at once and the partly written file is **kept** (with a message), not deleted. A **heartbeat line every 5 seconds** goes to the log with counts of everything written or dropped. That heartbeat is how the recording bugs were found.

**Quitting:** `applicationWillTerminate` calls `finishForQuit()`, which blocks up to 5 seconds so the file is finished properly. **Crash safety does not work as intended.** The code asks the writer for fragments (`movieFragmentInterval`), but the files it produces are ordinary MP4s (`ftyp`, `mdat`, `moov`, with no `moof` boxes); if the app dies mid-recording, only the first few seconds, written before an early header, are playable. If you need this, test with a QuickTime `.mov` or find another approach.

**Settings keys:** `recording*`. Folder: `~/Movies/Mildly Interesting Notch` unless you choose another (kept as a security-scoped bookmark).

**Needs:** Screen Recording permission, the microphone entitlement (`device.audio-input`) and `NSMicrophoneUsageDescription`, the Movies entitlement (`assets.movies.read-write`).

**Watch out for:** an intermittent finish failure (writer error `-16341`) happened in several recordings with mic switching. It stopped reproducing after the changes above but the exact cause was never proven. If a recording ever says "may be cut short", read the log (heartbeat lines and `anomaly:` lines) before changing anything. See [07](07-troubleshooting.md).

---

## Volume mixer

**What:** a Volume tab with the system volume, an output device menu, and a slider and mute button per app that is playing sound. Per-app volume needs macOS 14.2 or later.

**Files:**
- `BoringNotchXPCHelper/AppVolumeMixer.swift`: the audio work (in the helper).
- `managers/MixerManager.swift`: the app's side (list, saved volumes, output devices).
- `components/Mixer/MixerView.swift` and `MixerSettings.swift`.

**How it works:** macOS has no per-app volume setting. The helper uses **Core Audio process taps**. For an app whose volume is below 100%:
1. a tap on the app's audio process(es) captures what they play and *mutes the originals*;
2. a private aggregate device combines the tap with the current output device;
3. a callback copies the captured audio to the output, multiplied by the volume.

An "app" is its main process plus helper processes that macOS says are working for it. Browsers play sound from helper processes (`com.brave.Browser.helper`, Safari's shared `com.apple.WebKit.GPU`), so the helper asks macOS for each process's *responsible process* with a private function (`responsibility_get_pid_responsible_for_pid`, looked up by name at runtime, which is what Activity Monitor uses). If Apple removes it, the code falls back to matching bundle ids, and Safari would stop being attributed correctly.

**Safeguards (these matter because a bug here can mute an app):**
- 100% means **no tap at all**.
- A tap that receives only silence from an app that is actually playing (what a denied permission looks like) is removed after about 3 seconds, so the app is never left muted, and the row says "Unavailable".
- Taps end when the helper ends, restoring normal sound.
- Taps are rebuilt when the default output device changes (a listener in the helper).
- A timer in the helper (every 2 s, only while taps exist) picks up processes that started later.

**Volumes** are saved by bundle id in `mixerAppGains` and re-applied when the app plays again.

**Watch out for:**
- **System Audio Recording permission** is required, and macOS only asks if the plist has `NSAudioCaptureUsageDescription` (a real key in `Info.plist`; see [03](03-recipes.md)). A command-line program cannot trigger the prompt, so the first spike test captured silence and proved nothing.
- Copy-protected audio may not be tappable. There is a little added latency.
- Safari/WebKit attribution depends on the private function above.

---

## Camera

**What:** the Camera tab (a mirror) with flip (mirror on/off), take photo, and switch camera if more than one is connected.

**Files:** `managers/WebcamManager.swift`, `components/Webcam/WebcamView.swift`.

**How it works:** an `AVCaptureSession` with a video input and an `AVCapturePhotoOutput`. The preview runs only while the tab is visible. **Flip** only mirrors the display and the saved photo; the setting is `cameraMirrored`. **Take photo** saves a JPEG to `~/Pictures/Mildly Interesting Notch/` and copies it to the clipboard; the photo is saved as shown (mirrored if the preview is mirrored). **Switch camera** cycles through the connected cameras and remembers the choice in `cameraDeviceID`.

**Needs:** Camera permission, and the `assets.pictures.read-write` entitlement to save photos.

---

## Clipboard history

**Inherited, basic.** `managers/ClipboardManager.swift` polls the pasteboard's change count every 0.5 s, keeps the last **10** text, image or file items (a limit in the code, `maxItems`; copied files are stored by location and as a private copy under `Clipboard/Files/<item id>/<index>/<name>` when they total 50 MB or less, and are pasted back as real files from that copy, not just their names; larger ones are pasted from where they are; the copies are deleted with the item) in `Clipboard/history.json`, ignores items marked concealed or transient (password managers), and pastes by putting the item on the pasteboard and asking the **helper** to press ⌘V (`postPasteKeystroke`). `components/Clipboard/ClipboardView.swift` is the tab. The shortcut ⌃⌘V opens the notch on it.

The README lists the planned upgrade (more items, search, pinning, a standalone panel, SQLite). None of it is built.

---

## HUD replacement

**Inherited.** Off by default (Settings → HUDs). When on, volume, brightness and keyboard backlight changes show in the notch instead of the standard macOS overlay.

- `observers/MediaKeyInterceptor.swift` creates a `CGEvent` tap that watches system-defined events (the media keys). It needs Accessibility, which it checks through the helper. **A tap can be switched off by macOS if it is ever slow**, and macOS then sends a special "tap disabled" event. The callback now recognizes that and re-enables the tap; an older version tried to turn it into an `NSEvent` and asserted.
- `managers/VolumeManager.swift` and `BrightnessManager.swift` read and set the levels. Screen and keyboard brightness go through the helper.
- The drawing is in `components/Live activities/` (`OpenNotchHUD`, `InlineHUD`, `SystemEventIndicatorModifier`), driven by sneak peeks in `BoringViewCoordinator` (`toggleSneakPeek`).

---

## Other inherited features

Not read in detail. Entry points:

- **Music:** `managers/MusicManager.swift` and `MediaControllers/` (Apple Music, Spotify, and system Now Playing through the vendored `mediaremote-adapter`). The home tab (`components/Notch/NotchHomeView.swift`) shows it. A YouTube Music controller exists but is hidden because it needs the network.
- **Shelf:** drag files onto the notch to park them. `components/Shelf/` (Models, Services, ViewModels, Views); persistence is in `ShelfPersistenceService`, under `boringNotch/Shelf` in Application Support.
- **Calendar and reminders:** `managers/CalendarManager.swift`, `Providers/CalendarServiceProviding.swift`, `components/Calendar/BoringCalendar.swift`.
- **Battery:** `managers/BatteryActivityManager.swift` and `components/Live activities/BoringBattery.swift`.
- **Onboarding, Tips, What's New:** `components/Onboarding/`, `Tips/`, `WhatsNewView.swift`.
- **Sparkle updater:** present from upstream, disabled by `Info.plist` keys. This app has no network entitlement and is not meant to update itself.
