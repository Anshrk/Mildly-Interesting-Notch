# Boring Notch, but better

My personal build of [Boring Notch](https://github.com/TheBoredTeam/boring.notch): it turns the MacBook notch into a small control center. It has extra features, some UX polish and a fully offline build.

macOS 14 Sonoma or later. Build it from source with Xcode (see below).

## Features

### Music
- Now Playing live activity with album art, a visualizer and playback controls
- Works with Apple Music, Spotify and any app that reports Now Playing
- With no music app open, play starts Spotify instead of Apple Music
- The notch opens straight to the music tab while something is playing
- A closed-notch progress ring and a pop-up when the song changes
- Clicking the album art opens the music app

### Clipboard history
- A clipboard tab with recent copies
- Click an item to paste it into the frontmost app
- Remove buttons on each item
- The list scrolls without triggering swipe-to-close

### Shelf
- Drag files onto the notch to park them
- AirDrop support
- Remove buttons on shelf items

### Camera
- A mirror tab with a live camera preview

### Calendar and reminders
- Calendar and reminders view, with full-access support on macOS 14

### System HUD replacement
- Volume, brightness and keyboard backlight indicators in the notch
- Battery and charging indicator with percentage

### Navigation and gestures
- Two-finger swipe to move between tabs, with slide transitions
- Swipe up or click outside the notch to close it
- Customizable gesture control and keyboard shortcuts
- Notch sizing tuned per display

### Fixes
- Onboarding can no longer leave the notch unusable
- The notch uses the macOS 14 full-access calendar and reminders usage strings

### Offline by design
- No update checks
- No online lyrics or remote animations
- Network entitlements removed
- YouTube Music is hidden, since it needs the network

## Build from source

Requires macOS 15.6+ and Xcode 26+.

```bash
git clone https://github.com/Pratyush038/boring-notch-but-better.git
cd boring-notch-but-better
open boringNotch.xcodeproj
```

Select the `boringNotch` scheme and press `Cmd + R`.

An ad-hoc signed build needs its permissions (Accessibility, camera, calendar and so on) granted again after each reinstall.

## Credits and license

Built on [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam, plus [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter) and ideas from [NotchDrop](https://github.com/Lakr233/NotchDrop). Licensed under GPL-3.0, same as upstream. See [LICENSE](LICENSE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
