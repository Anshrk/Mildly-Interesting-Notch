# 03 API reference (apiVersion 1)

Everything is a global. Plain JavaScript (ES2020 features such as `let`, `const`, arrow functions, `Object.assign`, `Array.prototype.includes`, template strings and `padStart` work).

Not available: `fetch`, `XMLHttpRequest`, `require`, `import`, `process`, `setTimeout`, `setInterval`, DOM. `Date`, `Math`, `JSON` and the rest of the language are there.

## `notch.plugin(definition)`

Call exactly once at the top level.

```js
notch.plugin({
  render: function () { return ui.text('Hello'); },   // required
  actions: { name: function (arg) { /* ... */ } }       // optional
});
```

- `render()` returns one UI element. Called when the plugin opens, after every action, and when `notch.refresh()` is called. Keep it fast and free of side effects; it may run often.
- `actions` is an object of functions. A button or checkbox whose `action` is `'name'` runs `actions.name(arg)`, where `arg` is the element's `arg` string (or `undefined`). After it returns, the app calls `render()`.
- If either throws, the user sees the message (with the line number) and a Reload button. Fix it, install, reload.
- A call that runs longer than 3 seconds marks the plugin "not responding" and offers to turn it off. Don't loop over large data.

## `notch.storage`

Your plugin's private data. Values are anything JSON can hold. At most 1 MB in total per plugin, keys up to 128 characters. Survives restarts and updates. Removed when the plugin is removed.

| Call | Does |
|---|---|
| `notch.storage.get(key, fallback)` | Returns the saved value, or `fallback` if there is none |
| `notch.storage.set(key, value)` | Saves `value`. `undefined` removes the key |
| `notch.storage.remove(key)` | Deletes the key |

Read, change, write back: objects are copies, so `set` again after changing them.

## `notch.preferences`

Read-only object with the values from `manifest.json` > `preferences`. See [Manifest](02-manifest.md#preferences).

## `notch.toast(message)`

Shows a short message on screen for two seconds. 200 characters at most.

## `notch.refresh()`

Asks the app to call `render()` again. You rarely need it, since an action already does that.

## `notch.clipboard` (permissions `clipboard.read`, `clipboard.write`)

| Call | Permission | Does |
|---|---|---|
| `notch.clipboard.read()` | `clipboard.read` | Returns the clipboard text, or `null` |
| `notch.clipboard.write(text)` | `clipboard.write` | Replaces the clipboard with `text` |

## `notch.system` (permissions `system.openURL`, `system.shortcuts`)

| Call | Permission | Does |
|---|---|---|
| `notch.system.openURL(url)` | `system.openURL` | Opens the URL. Only `http`, `https`, `mailto`, `shortcuts` and `x-apple.systempreferences` schemes work. `file:` and everything else throws |
| `notch.system.runShortcut(name)` | `system.shortcuts` | Runs a shortcut from the Shortcuts app by name |

Calling one without the permission throws: `This plugin has not been given the "clipboard.read" permission. Add "clipboard.read" to "permissions" in manifest.json.`

## `notch.log(...)` and `console.log(...)`

Writes to the system log, tagged with your plugin id. View with `log stream --predicate 'eventMessage CONTAINS "[plugin"'` in Terminal, or Console.app.

## UI elements

`render()` returns one element; containers hold others. The last argument of every builder is an optional object of **options**.

### Containers

| Builder | Notes | Options |
|---|---|---|
| `ui.column(children, o)` | Stacks top to bottom | `spacing` |
| `ui.row(children, o)` | Left to right | `spacing` |
| `ui.scroll(children, o)` | A vertical column that scrolls. Use it for long lists, the notch is short | `spacing` |
| `ui.grid(children, o)` | Equal columns | `columns` (1 to 12, default 4), `spacing` |

### Content

| Builder | Does | Options |
|---|---|---|
| `ui.text(text, o)` | A line of text | `style`: `title`, `body` (default), `caption`, `mono`. `color` |
| `ui.icon(symbol, o)` | An SF Symbol | `size` (points, default 14), `color` |
| `ui.progress(value, o)` | A bar, `value` from 0 to 1 | `color` |
| `ui.divider()` | A thin line | |
| `ui.spacer()` | Pushes siblings apart in a row or column | |

### Controls

| Builder | Does | Options |
|---|---|---|
| `ui.button(text, action, o)` | A button that runs `actions[action]` | `icon`, `arg`, `color`, `style: 'fill'` (full width). Use `''` as text for an icon-only button |
| `ui.checkbox(text, checked, action, o)` | A tick circle with a label. Pressing runs the action | `arg`, `color` (tick color, default green) |

`arg` is always a **string**. To pass an object, use `JSON.stringify` and `JSON.parse`, or an id.

### Colors

`red`, `orange`, `yellow`, `green`, `blue`, `purple`, `pink`, `gray`, `white`. Anything else uses the default.

### Limits

At most 400 elements, nested at most 10 deep, and 256 KB of output. The notch's plugin area is about 360 × 120 points, so design for two to four rows, or use `ui.scroll`.

### Raw form

Builders return plain objects, so you can write `{ type: 'text', text: 'Hi', style: 'title' }` yourself. Unknown `type` values make `render()` fail with a message listing the valid ones.

## Errors you can expect

| Message | Meaning |
|---|---|
| `The plugin must define render()` | `notch.plugin` was called without a `render` function |
| `Unknown action "x". Add it under actions: { ... }` | A button names an action that doesn't exist |
| `Unknown UI element "x"` | A `type` that isn't in the list above |
| `Storage is full` | Over 1 MB saved |
| `Can't open "…". Allowed: …` | A URL scheme that isn't allowed |
