# Mildly Interesting Notch

A personal Swiss-army-knife for the MacBook notch. It started from [Boring Notch](https://github.com/TheBoredTeam/boring.notch) and is now maintained as its own project: a notch control center plus small, local versions of the utilities I'd otherwise run separately (Raycast Notes, Maccy, Rectangle, Shottr, SoundSource).

Fully offline and private: no network entitlement, no accounts, no analytics, no update checks. macOS 14 Sonoma or later.

**Legend:** `[x]` done and tried by hand, `[ ]` not done. "Built" means it compiles but I haven't verified it by hand yet.

---

## Progress

### Notch (inherited from Boring Notch)
- [x] Now Playing live activity: album art, visualizer, playback controls (Apple Music, Spotify, anything that reports Now Playing)
- [x] Clipboard tab with the 10 most recent copies, click to paste
- [x] Shelf: drag files onto the notch, AirDrop
- [x] Camera mirror tab
- [x] Calendar and reminders view
- [x] Volume, brightness and keyboard backlight HUD replacement, battery indicator
- [x] Swipe gestures, customizable shortcuts, per-display sizing
- [x] Offline build: no update checks, no network entitlements

### 1. Floating notes
- [x] Always-on-top panel, ⌥⌘N to toggle, Esc to hide, works across Spaces and full-screen apps
- [x] One Markdown file per note, autosaved, in `Application Support/boringNotch/Notes/`
- [x] Settings: enable, hotkey, opacity, font size, monospaced
- [ ] Live Markdown formatting: headings, bold, italic, strikethrough, inline code, links, quotes, lists (built)
- [ ] Clickable checklists (`- [ ]`), list continuation on Return (built)
- [ ] Fenced code blocks with syntax highlighting (built, single-line, generic keywords)
- [ ] Search across notes (built)
- [ ] Pin and favorite notes, favorites filter (built)
- [ ] Auto-size the window to the note's content, setting off by default (built)
- [ ] Word, character and reading-time counts (built)
- [ ] Export as `.md`, copy as Markdown, duplicate (built)
- [ ] Notes tab in the notch: compact list, click to open in the panel (built)
- [ ] Share via AirDrop, and Export, with an editable file name and extension; default extension is a setting, `md` out of the box (built)
- [ ] Collapsible notes sidebar, remembered between launches, ⌘\ (built)
- [ ] Tutorial note: pinned first note on a fresh install, re-add from the ••• menu (built)
- [ ] Copy as rich text
- [ ] Click-through when the panel isn't focused
- [ ] Markdown preview, true multi-line code block highlighting

### 2. Clipboard manager upgrade
- [ ] Standalone non-activating floating panel (paste without the target app losing focus)
- [ ] Capacity setting (default 200, up to 1000) and expiry for unpinned items
- [ ] SQLite storage instead of `history.json`, de-duplication by content hash
- [ ] Fuzzy search, filters by type and source app
- [ ] Pin items, previews for long text and images
- [ ] Paste as plain text, copy without pasting, multi-paste (hold ⌥)
- [ ] Per-app exclusion list, pause recording
- [ ] Later: merge selected items, OCR of copied images

### 3. Window management (Rectangle-style snapping)
Hotkeys only, no icon. Settings → Windows. Off by default.
- [x] Halves, with the hotkeys working end to end (helper, Accessibility, signing)
- [ ] Quarters, thirds and two-thirds (built)
- [ ] Maximize, almost maximize, maximize height, center, larger, smaller (built)
- [ ] Next/previous display, keeping relative position and size (built)
- [ ] Restore the window's size from before it was snapped (built)
- [ ] Repeat Left/Right Half to cycle half, two thirds, one third (built, setting)
- [ ] Gap between windows setting (built)
- [ ] Ignored apps list (built)
- [ ] Every shortcut configurable, Rectangle's defaults, restore-defaults button (built)
- [ ] Hotkeys are released while the feature is off (built)
- [ ] Windows with a minimum size are nudged back on screen instead of hanging off it (built)
- [x] Done without turning the App Sandbox off: window control lives in the unsandboxed XPC helper
- [ ] Verified on multiple displays arranged above, below and beside the main one
- [ ] Optional drag-to-edge snapping with a preview overlay

### 4. Screenshot tool
- [ ] Area, fullscreen and window capture, copy and/or save
- [ ] Annotation editor: arrow, shapes, text, highlighter, blur, number badges, crop, undo/redo
- [ ] Pixel ruler, color picker, OCR, pin to screen, backdrop/beautify
- [ ] Later: scrolling capture, delayed capture, history

### 5. Screen recording
- [ ] Full screen, display, window or region, with system audio and microphone
- [ ] Start/stop hotkey, indicator and timer, live activity in the notch
- [ ] Frame rate, cursor and click highlighting, countdown, GIF export
- [ ] Finalizes the file if the app quits mid-recording

### 6. Volume mixer
- [ ] Spike: prove Core Audio process taps work on this macOS before any UI
- [ ] Per-app volume and mute, remembered by bundle id
- [ ] Output device switching

### 7. Stretch
- [ ] Opt-in auto-tiling (master and stack per display, `AXObserver`, clear off switch)

### Housekeeping
- [x] Own bundle id (`mildlyinteresting.notch`)
- [x] README is the single place for the feature list and progress
- [x] User-visible name is "Mildly Interesting Notch" (app, windows, menus, permission text, About links)
- [ ] Rename internal identifiers (`boringNotch` target, scheme and folders). They are invisible to users, and the data folders under Application Support keep their old name on purpose so existing notes and history survive
- [ ] Replace upstream `CONTRIBUTING.md`, `SECURITY.md` and `.github` CI/release files
- [ ] Align the Xcode version note below with what actually builds

---

## Build from source

Requires macOS 14 or later and a recent Xcode (builds with Xcode 27).

```bash
git clone <this repository>
cd Mildly-Interesting-Notch
open boringNotch.xcodeproj
```

Select the `boringNotch` scheme and "My Mac", pick your own Team under Signing & Capabilities, and press `Cmd + R`.

Sign with a real Apple Development certificate. Ad-hoc signed builds lose their permissions (Accessibility, Screen Recording, camera, calendar) after every rebuild.

## Development notes

Rules for adding a feature, so the project stays maintainable:

- **Layout:** business logic in `boringNotch/managers/`, SwiftUI in `boringNotch/components/<Feature>/`, one `Defaults` key per setting in `models/Constants.swift`, hotkeys in `Shortcuts/ShortcutConstants.swift`, notch tabs in `NotchViews` (`enums/generic.swift`).
- **New files must be added to the Xcode project.** The main folder is a normal group, not a synced one, so a file on disk isn't built until it's registered in `project.pbxproj`.
- **Every feature has an on/off toggle** and does nothing while off: no polling, no event taps, no windows.
- **Missing permissions fail gracefully:** a clear message and a link to the right System Settings pane, never a crash or silent failure.
- **Privacy and offline:** user content (clipboard, notes, screenshots) stays local and concealed pasteboard types are never stored. The app has no network entitlement, so don't add network calls.
- **App Sandbox stays on.** Anything that needs to control other apps (Accessibility: window moves, paste keystrokes) goes through the unsandboxed XPC helper (`BoringNotchXPCHelper`). The protocol exists as two copies, `BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift` and `boringNotch/XPCHelperClient/BoringNotchXPCHelperProtocol.swift`; keep them identical when adding methods.
- **Permissions in use or planned:** Accessibility, granted to the helper (paste, window control), Screen Recording (screenshots, recording), audio capture (mixer), Microphone (recording).
- **Done means:** builds with no new warnings, has a Settings toggle, doesn't regress the notch (music, shelf, HUD, calendar, camera, gestures), this README updated, and a commit that says what changed and why.

## Credits and license

Started from [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam, and uses [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter), with ideas from [NotchDrop](https://github.com/Lakr233/NotchDrop). Licensed under GPL-3.0, the same as upstream. See [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
