# 07 Troubleshooting

## The plugin doesn't appear in Settings

- Press **Reload Plugins**.
- Look at the red/orange line under the list: a folder with a problem is listed there with the reason (for example `the folder is named "x" but "id" is "y"`).
- Run `python3 scripts/notch-plugin.py validate <folder>` for the same checks with more detail.
- Is **Enable plugins** on?

## The Plugins tab isn't in the notch

The tab shows only when Enable plugins is on **and** at least one plugin is switched on. Open the notch again after changing it.

## "The plugin did not call notch.plugin(…)"

The file ran but never registered. Make sure it has `notch.plugin({ render: function () { … } });` at the top level, not inside another function.

## A message with a line number

Script errors include `(line N)` of your `index.js`. Common ones:

| Message | Fix |
|---|---|
| `Can't find variable: fetch` / `setTimeout` / `require` | Not available. See [API reference](03-api-reference.md) |
| `This plugin has not been given the "…" permission` | Add the permission to `manifest.json`, install, then turn the plugin off and on to approve it |
| `Unknown action "x"` | The button's action name doesn't match a key under `actions` |
| `Unknown UI element "x"` | A raw object has a wrong `type`; use the `ui.*` builders |
| `render() must return a UI node` | `render` returned `undefined` (forgot `return`) or a string. Wrap text in `ui.text(...)` |
| `JSON Parse error` after storage | You stored something that isn't JSON, like a function |

## "not responding"

Your code ran longer than 3 seconds. Look for a `while` loop that never ends or work on a huge list. Turn the plugin off, fix it, and **quit and reopen the app** to free the stuck thread. While a plugin is stuck the app won't send it more clicks, so you can't pile up blocked threads. A plugin that loops forever as soon as it loads (top level of `index.js`) is caught the same way.

## My changes don't show

Install again (`notch-plugin.py install`), press **Reload Plugins**, then close and reopen the plugin from the launcher.

## Updated plugin turned itself off

It now asks for more permissions than you approved. Turn it on again and approve.

## Debugging

- Use `notch.log('value', x)` and watch it with Terminal: `log stream --predicate 'eventMessage CONTAINS "[plugin"'`
- Show a value in the UI while you work: `ui.text(JSON.stringify(notch.storage.get('log')), { style: 'mono' })`
- The data of a plugin is at `~/Library/Containers/mildlyinteresting.notch/Data/Library/Application Support/boringNotch/PluginData/<id>/storage.json`. Delete it to reset a plugin.
