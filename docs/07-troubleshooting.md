# 07 Troubleshooting

Each entry is a symptom, the cause that was found, and the fix. Most of these cost real time once. When something breaks, check here first, then use the method at the bottom.

## Building and running

| Symptom | Cause | Fix |
| --- | --- | --- |
| `cannot find 'X' in scope` for a type you just wrote | The new file is not in the Xcode project, so it is not compiled | Add it through Xcode (New File), or drag it into the group with the `boringNotch` target ticked. See [03](03-recipes.md). |
| `No signing certificate "Mac Development" found` | No certificate exists yet | Xcode → Settings → Accounts → your Apple ID → Manage Certificates → **+** → Apple Development. Then set your Team on **both** targets. |
| The app builds but permissions vanish every rebuild | Ad-hoc signing ("Sign to Run Locally") | Fix signing; see [05](05-permissions-and-signing.md). |
| `Xcode can't open because a library it needs failed to load … /Library/Developer/PrivateFrameworks` | Frameworks left over from an older Xcode | Remove the stale ones in that folder, then `sudo xcodebuild -runFirstLaunch` (accept the license with `sudo xcodebuild -license accept` first) |
| `value of type 'any BoringNotchXPCHelperProtocol' has no member 'x'` | The two copies of the protocol file differ | Copy the helper's file over the app's, see [03](03-recipes.md) |
| `'AudioHardwareCreateProcessTap' is only available in macOS 14.2` | The deployment target is 14.0 | Mark the type `@available(macOS 14.2, *)` and guard calls with `#available` (see `AppVolumeMixer.swift`) |
| A warning from `swiftui-introspect` about a deprecated initializer | The package's own code | Ignore |
| The feature you changed behaves as before | You are running the old build | Compare the running app's start time (`ps -o lstart -p <pid>`) with the build time. Stop in Xcode and run again. |
| The helper still runs old code after Stop | It is attached to Xcode's debugger and cannot be killed from the terminal | Press **Stop in Xcode**. `pkill` and `kill -9` do not work on it. |
| Settings shows the feature but its tab or button is missing | Old build, or the setting is off | Check the setting; check the build |

## Shell traps on this Mac

- `log` in zsh is a built-in, not the macOS tool. Always write `/usr/bin/log`.
- `grep` may be an alias for `ugrep` with different regex rules; `ls -t` may be an alias for a different tool. Use `command ls` or Python when scripting.
- `timeout` does not exist on macOS.
- Commands starting with `sudo` ask for your Mac password in Terminal. Type them yourself.

## Permissions

| Symptom | Cause | Fix |
| --- | --- | --- |
| The Windows "Enable" switch is greyed out | The helper does not have Accessibility | Grant it (Settings → Windows → Request Accessibility). If it was granted before, it is stale from an older signature: remove the entry and grant again. |
| A permission was granted but the feature still does nothing | Screen Recording needs a restart; or the entry is for an old build | Quit and reopen the app; remove and re-add the entry |
| The audio-capture prompt never appears | `NSAudioCaptureUsageDescription` is missing from the *built* `Info.plist` (as a build setting it is ignored) | Add it to `boringNotch/Info.plist` and the helper's plist, rebuild, and check with `plutil -p` |
| A command-line test of audio taps captured silence | A command-line tool cannot show the permission prompt, so permission was simply never granted | Test inside the app instead |

## Features

**Window snapping does nothing, or moves the wrong window.** Check Accessibility (above). Check that Rectangle or Raycast is not holding the same shortcut. If the helper logs Accessibility error `-25204`, the lookup of "which app is in front" is happening in the helper; it must be done by the main app, which sends the process id. The helper cannot ask the system-wide Accessibility object for the focused app.

**A screenshot or recording picker is stuck on screen.** It should cancel on Esc, right-click, or after 30 seconds. If it ever gets stuck, ⌘⌥Esc opens Force Quit. The overlay once crashed on a stale reference (see [04](04-features.md#screenshots)).

**Screenshot shortcut does nothing.** Is "Enable screenshot tools" on (the shortcuts are released while it is off)? Is Screen Recording allowed, and did you restart the app after allowing it? Is another app (Shottr) holding ⌘⇧1 or ⌘⇧2?

**The Screenshot tab is not in the row.** It exists only while a capture is waiting. Take a screenshot first.

**The notch's last tab icon is hidden behind the camera.** Too many tabs for the space. See "Width warning" in [03](03-recipes.md).

**A recording stops early, says "may be cut short", or says "nothing saved".** Read the recording log:

```bash
/usr/bin/log show --last 10m --info --style compact \
  --predicate 'subsystem == "mildlyinteresting.notch" AND category == "recording"' | grep -v "frame status"
```

Look at the 5-second `heartbeat:` lines (is the writer state `1`, is video still being appended, are both audio counts rising?) and for `writer failed:`, `finishing failed:` and `anomaly:` lines. Known history:
- A writer error `-16341` ("AVFoundationErrorDomain -11800") appeared several times in recordings where the microphone was switched off and on. First cause tried: dropped microphone samples left a hole in the track (now written as silence). Later changes: audio re-timing and video order checks. After those it stopped reproducing in testing, but a root cause was never proven. If it comes back, the anomaly lines and heartbeat will show what the timing looked like.
- Early on, a failed finish **deleted** the file. It now keeps it.
- A file that is large but plays only a few seconds (the writer never finished, so the rest has no index) is not recoverable with normal tools.

**A recording plays but has no microphone track.** The microphone must have been allowed by macOS when the recording started; the Mic switch in the Ready panel asks for it. It needs macOS 15.

**Per-app volume: slider has no effect or the row says "Unavailable".** System Audio Recording permission is missing, or the app's audio cannot be tapped. The helper removes a silent tap on purpose so the app is not left muted. Check the permission and `/usr/bin/log … category == "mixer"`.

**Safari is missing from the Volume list.** It only shows apps that are playing sound, and Safari's sound comes from a shared WebKit process that is matched to Safari by a private macOS function. If that function ever stops working, only bundle-id matching is left and Safari is not found.

**Media keys or the HUD stop working after a while.** macOS disables a slow event tap. Fixed by re-enabling it in `MediaKeyInterceptor`; if it returns, look there first.

**Crash or hang when stopping a recording while quitting.** `applicationWillTerminate` waits up to 5 seconds for the file to finish. Do not make that wait longer, and never block the main thread on something that needs the main thread.

## Console noise that is harmless

Seen repeatedly in the Xcode console. None was linked to a failure that was investigated:

- `CGImageDestinationCreateWithData … invalid capacity (0)` / `no images added`: appears at startup, before any capture, so it is not from the screenshot code. Source not tracked down.
- `PRECONDITION FAILURE: Process is sandboxed but '…mach-lookup.global-name' doesn't contain 'com.apple.audioanalyticsd'`: macOS audio analytics being blocked by the sandbox. Ignorable.
- `AddInstanceForFactory: No factory registered for id F8BB1C28-…`: an audio plug-in lookup.
- `Unable to obtain a task name port right for pid …`, `CMIO_DAL_CMIOExtension_Device … legacy uuid isn't present`, `Not showing popover because the view has no window`.

## How to investigate anything (the method that worked)

1. **Make it happen with logging on.** The app logs to the unified log with the subsystem `mildlyinteresting.notch`. Add log lines before you theorize; they paid for themselves repeatedly.
2. **Compare a case that works with one that fails.** Almost every bug here was found by asking "what is different between the recording that finished and the one that did not": mic switched or not, screenshot or not, which build.
3. **Check which build is running.** Many "it still fails" reports were an old copy still running.
4. **Look at the files.** Is the output file the right length? What is inside it?

   ```bash
   ffprobe -hide_banner "Recording … .mp4"        # tracks, length (if ffmpeg is installed: brew install ffmpeg)
   mdls -name kMDItemDurationSeconds "Recording … .mp4"
   ```

   Box layout of an MP4 (a finished file is `ftyp`, `mdat`, `moov`; a file with a big `mdat` and no `moov` after it was never finished):

   ```python
   import struct, os, sys
   p = sys.argv[1]; size = os.path.getsize(p); f = open(p, "rb"); pos = 0
   while pos < size:
       f.seek(pos); h = f.read(16)
       sz, typ = struct.unpack(">I4s", h[:8])
       if sz == 1: sz = struct.unpack(">Q", h[8:16])[0]
       if sz == 0: sz = size - pos
       print(typ.decode("latin1"), pos, sz); pos += sz
   ```

5. **Check macOS's own records.** For permissions: the `tccutil` and `sqlite3` commands in [05](05-permissions-and-signing.md). For crashes: `~/Library/Logs/DiagnosticReports/` contains `.ips` files named after the app; the first lines say which thread crashed and where.
6. **Fix one thing at a time and say what you could not verify.** Several fixes here were "probably" fixes. The README's "(built)" markers exist to keep track of what is confirmed by hand and what is not.
