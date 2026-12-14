# 08 Decisions

Why things are the way they are. Read this before "fixing" something that looks odd; there is usually a reason. Each entry says what was decided, why, and what it costs.

## Keep the App Sandbox on, and put privileged work in a helper

**Decision:** the main app stays sandboxed. Anything the sandbox forbids (controlling other apps' windows, reading other processes, tapping other apps' audio) happens in the unsandboxed XPC helper.

**Why:** turning the sandbox off would move the app's data container, so existing notes, clipboard history and settings would stop being found, and a migration would be needed. It also removes protection from everything, not just the one feature. The helper already existed (from upstream) for Accessibility and brightness, so adding methods to it was the smaller change.

**Cost:** every privileged feature needs a protocol method, a helper method and a client wrapper. The protocol file must be kept identical in two places.

## The main app decides, the helper only acts

**Decision:** for window snapping, the main app finds the frontmost app and sends its process id; the helper only reads and moves that app's window. Same shape elsewhere: the app computes, the helper executes.

**Why:** the helper has no run loop of an ordinary app. `NSWorkspace.frontmostApplication` goes stale there, and asking the system-wide Accessibility object for the focused app failed with error `-25204`. The main app is a real app and knows which app is in front.

## Off by default for anything that grabs keys or needs a permission

**Decision:** window management, screenshots and recording are off until switched on in Settings, and their hotkeys are released while off.

**Why:** global hotkeys can clash with other apps (Rectangle, Raycast, Shottr), and a feature that needs a permission should explain it before asking. The costs: a first-time user has to find the switch.

## Plain files, no database, for notes

**Decision:** one Markdown file per note, plus a tiny `meta.json` for pin and favorite flags. Editing happens in an `NSTextView` that only styles, never changes, the characters.

**Why:** the notes stay readable, searchable and backed up by anything, outside the app too. The files stay clean because styling is attributes only.

**Cost:** search reads everything into memory (fine for hundreds of notes). Highlighting is per line. Not a good fit for tens of thousands of notes.

## Screenshots: nothing is copied or saved until you choose

**Decision:** after a capture the notch shows a tab with Copy, Save, Pin, OCR, AirDrop, Discard. Automatic copy and automatic save are optional settings, off by default.

**Why:** the stated goal was "choose what happens", like Shottr, instead of cluttering the clipboard and a folder with every capture. **Cost:** a capture you ignore is lost after ten minutes or when you take another.

## The Screenshot and Recording tabs exist only when needed

**Decision:** they are added to the tab row while a capture or recording exists, and are put at the front.

**Why:** the row is short (the camera cutout takes the middle). A permanent tab for each feature would push icons under the cutout. At the front, the new tab is never the one hidden.

## The notch never takes keyboard focus

**Decision:** upstream's notch window has `canBecomeKey = false`, and this project kept it.

**Why:** the notch opens while you are typing in another app; it must not steal that. **Consequence:** the Screenshot tab has no keyboard shortcuts. The planned annotation editor would be a normal window and can have them.

## Recording: write the microphone as silence instead of leaving gaps

**Decision:** when the mic is switched off during a recording, the microphone track keeps being written, but with zeroed samples.

**Why:** dropping the samples left a hole in the middle of the track, and the file writer failed to finish files that had one. **Cost:** the mic stays active in macOS (the orange indicator may stay on) until the recording ends.

## Recording: keep a partly written file

**Decision:** when the file writer fails, recording stops immediately and the file on disk is kept, with a message.

**Why:** the first version deleted it and reported "nothing saved", which lost recordings whose first part was fine. **Known gap:** an unfinished MP4 plays only the first few seconds, so the kept file may be short. Crash safety through fragmented MP4 was attempted and does not produce fragments here.

## Per-app volume with Core Audio process taps and a private lookup

**Decision:** use public process-tap APIs, plus a private function (`responsibility_get_pid_responsible_for_pid`, found by name at runtime) to link helper processes such as Safari's to their app.

**Why:** there is no public per-app volume. Without the lookup, Safari's sound is not attributable to Safari. The function is what Activity Monitor uses. **Risk:** Apple could remove it; the code falls back to bundle-id matching, which loses Safari.

## Offline by default, with one opt-in update check, and no Sparkle

**Decision:** the app was fully offline. It now has the `network.client` entitlement for a single purpose: an optional "newer version available" check (Settings → About), **off by default**. It asks `api.github.com` for the latest release, compares version numbers, and only ever shows a notice and the Homebrew command. Only a plain `vX.Y.Z` tag and a link into this repository are accepted from the answer. The updater (Sparkle, from upstream) is in the project but disabled, and it stays that way.

**Why:** people who install through Homebrew or a zip otherwise never learn there is a newer version. A self-installing updater (Sparkle) needs signing keys, notarization to be pleasant, and a hosted feed, so it is not worth it here. A passive notice gives most of the benefit.

**Cost:** the README can no longer say "no network entitlement". It says "offline by default". If the switch is never turned on, the app makes no requests.

**Why:** a private, offline tool. An optional "upload a note to a paste site" feature was added and then **removed** (the upload failed, and AirDrop covers sharing). **To do something with a network later:** add `com.apple.security.network.client` deliberately and update the README's claim.

## Free signing, own Homebrew tap

**Decision:** sign with a free Apple Development certificate; distribute through GitHub Releases and a personal Homebrew tap.

**Why:** the $99 Apple Developer Program is only needed for notarization. The official Homebrew cask list requires it, a personal tap does not. **Cost:** other people see a Gatekeeper block on first launch (see [06](06-releasing.md)).

## Renaming: user-visible only, and not the data folders

**Decision:** the app name, window titles, menus and prompts were renamed. The Xcode target and scheme, the source folders, and the `boringNotch` data folders in Application Support were not.

**Why:** renaming internals is invisible to users and risky. Renaming data folders would orphan existing user data. The README's housekeeping list tracks this as undone.

## The task manager was built and then removed

A Tasks tab (running apps with CPU and memory, quit and force quit) was built and removed before the first release because it was not wanted. It is preserved in git history: it was added in commit `f570598` ("Add task manager, camera controls, volume mixer and Homebrew packaging") and removed in `9022537` ("Remove the task manager"). `git revert 9022537` restores it.

## Docs live next to the code

**Decision:** the README holds the checklist and install steps; this `docs/` folder holds everything else. Update them with the code.
