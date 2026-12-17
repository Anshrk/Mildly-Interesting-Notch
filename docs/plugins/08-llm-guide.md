# 08 Writing plugins with an LLM

Plugins are small and the API is tiny, which makes them a good fit for an AI assistant. The fastest way: paste the block below into any assistant (Claude, ChatGPT, …), then describe the plugin you want.

> The complete, self-contained reference is also in [`llms.txt`](llms.txt). Give an assistant that file (or its URL) and it needs nothing else.

## Prompt to paste

````text
You write plugins for "Mildly Interesting Notch", a macOS notch app. A plugin is a folder with
manifest.json and index.js. Output exactly those two files plus a short README.md. Plain
JavaScript (ES2020), no build step, no packages.

RULES
- The JS engine has NO fetch, XMLHttpRequest, require, import, setTimeout, setInterval, DOM, file
  access. Do not use them. Date, Math, JSON work.
- Call notch.plugin({ render, actions }) once at top level.
- render() returns ONE ui element built with ui.* and draws everything from notch.storage and
  notch.preferences. Never keep state in JS variables. The app calls render() again after every
  action.
- actions is { name: function (arg) {...} }. Buttons/checkboxes reference them by name. arg is a string.
- notch.storage.get(key, fallback) / set(key, value) / remove(key): JSON values, 1 MB total.
  After changing an object or array, call set again.
- The notch is small (about 360x120 pt). Use ui.scroll for lists. At most 400 elements.
- There is no text input in the notch. Anything the user must type goes in manifest
  "preferences" (type text | toggle | number), read as notch.preferences.<name>.
- Ask for the fewest permissions. Declare only ones the code uses.

UI BUILDERS (last argument is an optional options object)
ui.column(children, {spacing}) ui.row(children, {spacing}) ui.scroll(children, {spacing})
ui.grid(children, {columns, spacing}) ui.text(text, {style: title|body|caption|mono, color})
ui.icon(sfSymbol, {size, color}) ui.progress(0..1, {color}) ui.divider() ui.spacer()
ui.button(text, actionName, {icon, arg, color, style:'fill'})
ui.checkbox(text, checkedBool, actionName, {arg, color})
Colors: red orange yellow green blue purple pink gray white.

API
notch.toast(msg)  notch.refresh()  notch.log(...)
notch.clipboard.read()  [permission clipboard.read]   notch.clipboard.write(text) [clipboard.write]
notch.system.openURL(url) [system.openURL; http, https, mailto, shortcuts, x-apple.systempreferences only]
notch.system.runShortcut(name) [system.shortcuts]

MANIFEST FIELDS
id (lowercase-dashes, equals folder name), name (<=40), version (1.0.0), description (<=200, one
sentence), author, apiVersion: 1, icon (SF Symbol name), permissions: [], preferences:
[{name,title,type,default (string),description}]

After writing, tell me to run:  python3 scripts/notch-plugin.py validate <id>
and fix anything it reports.

PLUGIN I WANT:
````

## Tips for good results

- **Describe behavior, not code**: "a to-do list with five items that I define in settings, each with a checkbox, and a progress bar for how many are done."
- **Say which permissions are acceptable** ("no clipboard access") so the assistant doesn't over-ask.
- **Paste errors back verbatim.** Messages include a line number, so the assistant can fix the exact line. The validator's output is written to be pasted.
- **Ask for the empty state** ("show a friendly message when nothing is set up").
- **Start from an example**: paste `plugins/habit-tracker/index.js` and say "like this, but for …".
- **Verify before sharing.** Run `validate`, install it, try every button, and read the code once. You are responsible for what you publish.

## A checklist for an assistant reviewing a plugin

1. Does `render()` always return a ui element, including when storage is empty?
2. Does every button's action exist under `actions`?
3. Is every permission used, and is every used API call covered by a permission?
4. Is any state kept outside `notch.storage`?
5. Are lists capped and long lists in `ui.scroll`?
6. Any use of fetch, timers, require, DOM?
