<p align="center"><img src="site/images/icon.png" width="112" alt="Mildly Interesting Notch app icon"></p>

# Mildly Interesting Notch

**Screen recording, per-app volume, window snapping, screenshots and notes, all inside the MacBook notch.**
Free, open source (GPL-3.0), fully offline.

**Website and demo clips: https://anshrk.github.io/Mildly-Interesting-Notch/**

![Per-app volume mixer in the notch](docs/images/mixer-demo.gif)

| Screenshot actions | Notes |
| --- | --- |
| ![Screenshot tab](docs/images/screenshot-tab.png) | ![Notes](docs/images/notes.png) |

## What it does

- **Screen recording** to MP4: area, window or full screen, system audio, optional microphone.
- **Per-app volume** sliders and mute, plus output device switching.
- **Window snapping**: halves, quarters, thirds, move between displays.
- **Screenshots**: area, window, full screen, OCR and color picker; choose copy, save, pin or AirDrop afterwards.
- **Floating Markdown notes** on a hotkey.
- **Plugins (beta, off by default)**: small JavaScript tools in their own notch tab, with permissions you approve. [Build one in 10 minutes](docs/plugins/01-quickstart.md).

It started from [Boring Notch](https://github.com/TheBoredTeam/boring.notch), through [Pratyush](https://github.com/Pratyush038)'s fork of it, and is now its own project: a notch control center plus small, local versions of the utilities I'd otherwise run separately (Raycast Notes, Maccy, Rectangle, Shottr, SoundSource). No network entitlement, no accounts, no analytics, no update checks. macOS 14 Sonoma or later.

## Install

Requires macOS 14 Sonoma or later. Per-app volume in the Volume tab needs macOS 14.2 or later.

### Option 1: Homebrew

```bash
brew tap Anshrk/tap
brew trust Anshrk/tap
brew install --cask mildly-interesting-notch
```

Recent Homebrew versions refuse to load casks from a third-party tap until you trust it, which is what `brew trust` does. Skip that line if your Homebrew doesn't have it. Homebrew also removes the macOS download warning for you (see the note under Option 2). To update or remove it:

```bash
brew upgrade --cask mildly-interesting-notch
brew uninstall --cask mildly-interesting-notch          # keeps your notes and settings
brew uninstall --cask --zap mildly-interesting-notch    # also deletes notes, history and settings
```

### Option 2: Download from GitHub Releases

1. Open the [Releases page](https://github.com/Anshrk/Mildly-Interesting-Notch/releases) and download `MildlyInterestingNotch-<version>.zip` from the latest release.
2. Unzip it and drag **Mildly Interesting Notch** into your **Applications** folder.
3. Move the app to Applications, then bypass the first-launch warning (see below) and open it.

> [!IMPORTANT]
> The app is signed with a free developer certificate and is **not notarized by Apple**, so macOS will warn that it can't be verified the first time you open it. This is expected. You only need to bypass it once, and Homebrew does it for you.
>
> **Recommended: Terminal (works every time).** After moving the app to Applications, run:
>
> ```bash
> xattr -dr com.apple.quarantine "/Applications/Mildly Interesting Notch.app"
> ```
>
> Then open the app normally.
>
> **Alternative: System Settings.** Open **System Settings → Privacy & Security**, scroll down, click **Open Anyway** next to "Mildly Interesting Notch was blocked", and confirm. This can fail for non-admin users, which is why Terminal is recommended.

### Updating

The app never checks for updates itself, because it stays fully offline. To update:

- **Homebrew:** `brew update && brew upgrade --cask mildly-interesting-notch`. `brew outdated --cask` shows whether a newer version exists.
- **Zip:** download the newest zip from [Releases](https://github.com/Anshrk/Mildly-Interesting-Notch/releases) and replace the app in Applications (repeat the first-launch step if macOS asks).
- **Hear about new versions:** on the repository page choose **Watch → Custom → Releases**, and GitHub will email you when one is published.

### First launch

The app lives in the notch and the menu bar. It asks for permissions only when you first use a feature that needs one:

| Permission | Needed for |
| --- | --- |
| Accessibility | Window management shortcuts, replacing the system volume/brightness HUD, pasting from clipboard history |
| System Audio Recording | Per-app volume in the Volume tab |
| Camera | The camera tab |
| Calendars and Reminders | The calendar view |

If a feature does nothing, check **System Settings → Privacy & Security** for the permission above. Window management and the HUD replacement also have their own switches in the app's Settings.

**Legend:** `[x]` done and tried by hand, `[ ]` not done. "Built" means it compiles but I haven't verified it by hand yet.

---

## Progress

### Notch (inherited from Boring Notch)
- [x] Now Playing live activity: album art, visualizer, playback controls (Apple Music, Spotify, anything that reports Now Playing)
- [x] Clipboard tab with the 10 most recent copies, click to paste
- [ ] Copied files (for example from Finder) are kept and pasted back as real files, not just their names. The app keeps a private copy (up to 50 MB per copy) so pasting still works if the original moved, and says so if it could only copy and not paste (built; a friend reported it working only some of the time, so it is not ticked yet)
- [x] Shelf: drag files onto the notch, AirDrop
- [ ] Shelf AirDrop brings the app forward before sharing so the AirDrop sheet can appear (built, not confirmed by hand)
- [x] Camera mirror tab
- [x] Calendar and reminders view
- [x] Volume, brightness and keyboard backlight HUD replacement, battery indicator
- [x] Swipe gestures, customizable shortcuts, per-display sizing
- [x] Offline build: no update checks, no network entitlements

### Camera
- [ ] Camera tab: flip (mirror on/off, remembered), take photo, switch camera when more than one is connected (built)
- [ ] Photos are saved to `Pictures/Mildly Interesting Notch` and copied to the clipboard, saved as shown (built)

### 1. Floating notes
- [x] Always-on-top panel, ⌥⌘N to toggle, Esc to hide, works across Spaces and full-screen apps
- [x] One Markdown file per note, autosaved, in `Application Support/boringNotch/Notes/`
- [x] Settings: enable, hotkey, opacity, font size, monospaced
- [x] Live Markdown formatting: headings, bold, italic, strikethrough, inline code, links, quotes, lists (built)
- [ ] Clickable checklists (`- [ ]`), list continuation on Return (built)
- [ ] Fenced code blocks with syntax highlighting (built, single-line, generic keywords)
- [ ] Search across notes (built)
- [ ] Pin and favorite notes, favorites filter (built)
- [ ] Auto-size the window to the note's content, setting off by default (built)
- [x] Word, character and reading-time counts
- [ ] Export as `.md`, copy as Markdown, duplicate (built)
- [x] Notes tab in the notch: compact list, click to open in the panel
- [ ] Share via AirDrop, and Export, with an editable file name and extension; default extension is a setting, `md` out of the box (built)
- [ ] Solid black background that matches the notch, with a button in the notes footer (and a setting) to switch to a see-through frosted one (built)
- [ ] Collapsible notes sidebar, remembered between launches, ⌘\ (built)
- [x] Tutorial note: pinned first note on a fresh install, re-add from the ••• menu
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

### 4. Screenshot tool (replacing Shottr)
Settings → Screenshots. Off by default; needs the Screen Recording permission. Built in slices.

Slice 1, capture:
- [x] Capture area (drag, size readout, Esc cancels, Space switches to picking a window)
- [ ] Capture full screen (the screen under the mouse) and capture a window (built)
- [ ] Retina PNG, copy to clipboard and/or save to a folder you choose (built)
- [x] Notch Screenshot tab: after a capture the notch opens to a tab with the capture and buttons for Copy, Save, Pin, Copy Text (OCR), AirDrop and Discard. The tab exists only while a capture is waiting
- [ ] Nothing is copied or saved until you click it in the notch tab. Automatic copy and automatic save are optional settings, both off by default. Choose where the actions show: notch tab, corner thumbnail, or nothing (built)
- [ ] Corner thumbnail alternative: copy, pin to screen, show in Finder (built)
- [ ] Pin to screen: a screenshot as a floating always-on-top window (built)
- [x] OCR: select an area and the recognized text is copied (Vision)
- [ ] Color picker: copies hex or RGB (built)
- [ ] Every shortcut configurable; hotkeys are released while the feature is off (built). Defaults: area ⌘⇧2, full screen ⌘⇧1, copy text ⌃⌥⌘O, window ⌃⌥⇧W, color picker ⌃⌥⇧C

Slice 2, editor (not started):
- [ ] Annotation editor opened from the thumbnail: arrow, rectangle, ellipse, line, text, highlighter, blur/pixelate, number badges, crop, undo/redo, export

Slice 3, Shottr-style utilities (not started):
- [ ] Pixel ruler / measure
- [ ] Backdrop / beautify: padding, background, shadow and rounded corners on export
- [ ] Later: scrolling capture, delayed capture, history of recent shots

### 5. Screen recording
Settings → Recording. Off by default; uses the same Screen Recording permission as screenshots.
- [x] Record an area, a window or the full screen to an MP4 (H.264), at 30 or 60 fps, area confirmed
- [x] Shortcuts: ⌃⌥⇧R records an area or window, ⌃⌥⇧G records the full screen; press the shortcut to choose, again to start, and once more to stop
- [x] Ready panel in the notch before recording: shows what will be recorded, with Microphone and System audio switches and Start / Cancel (pressing the shortcut again also starts). The notch then closes and stays closed while recording
- [x] Recording tab in the notch while recording: live timer, Stop and a live Mic button if you open the notch; after stopping it offers Show in Finder, Open and Done
- [x] System audio
- [x] Microphone as a separate audio track, off by default. Needs macOS 15. Switching it off while recording writes silence instead of leaving a gap, because a gap in the middle of the track made the file writer fail and the recording was lost (fixed; switching it on and off during a recording worked in a hand test). The microphone stays in use by macOS until the recording ends, even while muted
- [ ] Optional countdown, cursor on/off, choice of output folder (built)
- [x] The notch and this app's other windows are left out of the recording
- [ ] Safe if the app quits: quitting the app finishes the file first (built). Crash safety is NOT working as intended: a file from a recording that was never finished only plays its first few seconds (the rest has no index). The fragment setting does not produce fragments for MP4 here; needs a separate test, for example with a QuickTime .mov
- [ ] If the file writer fails mid-recording, recording stops and the part already written is kept (it used to be deleted). Samples with bad timestamps are skipped, and the full error is logged (built, not yet confirmed to fix the failure seen at 21:24)
- [ ] Recording indicator in the closed notch
- [ ] Pause and resume, GIF export

### 6. Volume mixer
Volume tab in the notch. Per-app volume needs macOS 14.2 or later.
- [x] Spike on macOS 26.7: Core Audio lists every audio process with its pid and bundle id, and creating a process tap, an aggregate device and an IO proc all succeed
- [x] Per-app volume and mute with Core Audio process taps, done in the XPC helper (needs the System Audio Recording permission, which macOS asks for the first time you move a slider)
- [x] An app's helper processes (for example browser helpers) are added to the app's tap
- [ ] Safety: 100% removes the tap; a tap that only hears silence from a playing app is removed so the app is never left muted; taps end when the helper does (built)
- [ ] Volumes are remembered by bundle id and re-applied when the app plays again (built)
- [ ] System volume slider and output device switching (built)
- [ ] Taps follow the output device when it changes, for example headphones (built)
- [x] Safari and other WebKit apps: their shared WebKit audio process is attributed to the right app with macOS's "responsible process" lookup, a private function found by name at runtime (falls back to matching by bundle id if it ever disappears)
- Known limits: copy-protected audio may not be tapped; a little added latency

### 7. Plugins (beta)
Off by default while it settles. A Plugins tab for small tools written in JavaScript. Docs in [`docs/plugins/`](docs/plugins/README.md), plugins in [`plugins/`](plugins/README.md). All offline: a plugin is installed by choosing its folder.
- [x] Plugin runtime: each plugin runs in its own JavaScriptCore engine with no network, files, shell or timers (built)
- [x] Declared permissions (clipboard, URLs, Shortcuts) that the user approves, and are enforced at runtime; an update that asks for more must be approved again (built)
- [x] Native UI from a description (rows, columns, grids, text, icons, buttons, checkboxes, progress), so plugins look like the app (built)
- [x] Private storage per plugin, settings fields (text, toggle, number) in Settings > Plugins, a "not responding" guard (built)
- [x] Example plugin (`habit-tracker`), plugin template, `scripts/notch-plugin.py` (new, validate, install) and CI that validates plugins (built)
- [x] Documentation: quickstart, manifest, API reference, cookbook, security, publishing, troubleshooting, and an AI-ready `llms.txt`
- [ ] Plugin access to the app's own tools (window snapping, screenshots, recording, mixer, notes) as new permissions
- [ ] Background ticks for timers and live widgets
- [ ] Browsable store page on the website, generated from `plugins/`

### 8. Stretch
- [ ] Idea, undecided: rework notes as a SideNotes-style panel docked to a screen edge (open by hotkey or edge, optional folders, colors and quick capture). Not started; open questions are whether it replaces the floating window, which edge, and how it opens
- [ ] Opt-in auto-tiling (master and stack per display, `AXObserver`, clear off switch)

### Housekeeping
- [x] Developer documentation in `docs/`: setup, architecture, recipes for adding things, how each feature works, permissions and signing, releasing, troubleshooting, decisions, learning resources. Keep it in step with the code
- [x] Published GitHub releases (`v0.1.0` to `v0.3.1`) and the `homebrew-tap` repository (`scripts/release.sh` produces the zip and the cask file for the next one)
- [x] Automated tests: a unit-test target with about 100 tests (snapping, notes, Markdown styling, clipboard, recording audio rules, screenshots, mixer rules). Run with `xcodebuild test -scheme boringNotchTests -destination 'platform=macOS'`
- [x] "Updating" instructions in the README. There is deliberately no in-app update check, to keep the app fully offline
- [x] Own bundle id (`mildlyinteresting.notch`)
- [x] README is the single place for the feature list and progress
- [x] User-visible name is "Mildly Interesting Notch" (app, windows, menus, permission text, About links)
- [ ] Rename internal identifiers (`boringNotch` target, scheme and folders). They are invisible to users, and the data folders under Application Support keep their old name on purpose so existing notes and history survive
- [ ] Replace upstream `CONTRIBUTING.md`, `SECURITY.md` and `.github` CI/release files
- [ ] Align the Xcode version note below with what actually builds

---


## Documentation

Full documentation for working on the project yourself is in [`docs/`](docs/README.md): [getting started](docs/01-getting-started.md), [architecture](docs/02-architecture.md), [how to add things](docs/03-recipes.md), [how each feature works](docs/04-features.md), [permissions and signing](docs/05-permissions-and-signing.md), [releasing](docs/06-releasing.md), [troubleshooting](docs/07-troubleshooting.md), [design decisions](docs/08-decisions.md) and [learning resources](docs/09-learning.md). Writing plugins: [docs/plugins](docs/plugins/README.md).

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

Started from [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam, by way of [Pratyush](https://github.com/Pratyush038)'s fork, which this project was forked from. Thank you to both for the foundation. It also uses [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter), with ideas from [NotchDrop](https://github.com/Lakr233/NotchDrop). Licensed under GPL-3.0, the same as upstream. See [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
