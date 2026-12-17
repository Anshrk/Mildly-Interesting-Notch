# 05 Permissions and security

## The model

A plugin runs in an isolated JavaScript engine that starts with **nothing**: no network, no files, no shell, no timers, no access to other plugins, to the app's data, or to other apps. The only door is the `notch` API, and each door that reaches your Mac needs a permission.

1. The plugin **declares** the permissions it needs in `manifest.json`.
2. When the user turns the plugin on, the app lists them in plain words and asks. The answer is saved.
3. At runtime the app **enforces** it: a call without permission throws an error. The plugin can't grant itself anything.
4. If an update asks for more, the plugin is turned off until the user approves again.

Every plugin can keep its own data (`notch.storage`, 1 MB) and show UI without any permission.

## Permissions

| Permission | The user sees | Grants |
|---|---|---|
| `clipboard.read` | Read what is on your clipboard | `notch.clipboard.read()` |
| `clipboard.write` | Put text on your clipboard | `notch.clipboard.write()` |
| `system.openURL` | Open web links and other URLs | `notch.system.openURL()` (http, https, mailto, shortcuts, system settings) |
| `system.shortcuts` | Run your Shortcuts | `notch.system.runShortcut()` |

Ask for the least you need. Store reviewers reject plugins that declare a permission their code never uses, and `notch-plugin.py validate` flags it.

## Other protections

- UI is **described, not drawn**: plugins can't open windows, overlay the screen or show fake system dialogs.
- **Limits**: 512 KB of code, 5 MB per folder, 1 MB of data, 400 UI elements, 3 seconds per call before "not responding".
- Each plugin has its **own engine and thread**. One that crashes or hangs doesn't stop the app or the others; the user can turn it off.
- The app has **no network entitlement at all**, so even a bug in the sandbox couldn't send data out.
- No code is downloaded or installed automatically. Plugins arrive only when the user chooses a folder.

## What a malicious plugin could still do

Be honest with users:

- With `clipboard.read` it can read anything you copied while it is open, including a password. It still has no way to send it anywhere, but a plugin could show it on screen. Grant `clipboard.read` rarely.
- With `clipboard.write` it can replace your clipboard with misleading text (for example a different crypto address). Check what you paste.
- With `system.openURL` it can open a phishing link in your browser.
- With `system.shortcuts` it can run any Shortcut you have, and a Shortcut can do a lot. Only install such plugins from authors you trust.
- Any plugin can lock up its own engine; the "not responding" guard lets you turn it off but doesn't free the stuck thread until you quit the app.

## For reviewers

Check that: the description matches the code; every permission is used and justified in the plugin's README; no obfuscated or minified code; no hidden URLs; the plugin works with no permissions where it can. See [Publishing](06-publishing.md#review-checklist).

## Reporting a vulnerability

If you find a way out of the sandbox, don't post it publicly. Open a private security advisory on the GitHub repository.
