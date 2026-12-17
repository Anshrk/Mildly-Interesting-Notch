# Plugins (beta)

> **Beta.** The plugin system is new. The API may change before 1.0, and plugins are off by default (Settings > Plugins > Enable plugins).

Plugins add small tools to a **Plugins** tab in the notch: a habit tracker, a snippet board, a Shortcuts launcher, a pomodoro counter. A plugin is a folder with a `manifest.json` and one JavaScript file. No build step, no packages.

| I want to… | Read |
|---|---|
| Make my first plugin in 10 minutes | [01 Quickstart](01-quickstart.md) |
| Look up `manifest.json` fields | [02 Manifest](02-manifest.md) |
| See every function and UI element | [03 API reference](03-api-reference.md) |
| Copy a pattern (counter, list, timer-like, form-like) | [04 Cookbook](04-cookbook.md) |
| Understand permissions and what plugins can't do | [05 Permissions and security](05-permissions-and-security.md) |
| Publish a plugin to the store | [06 Publishing](06-publishing.md) |
| Fix an error | [07 Troubleshooting](07-troubleshooting.md) |
| Have an AI write the plugin for me | [08 Writing plugins with an LLM](08-llm-guide.md) |

The worked example is [`plugins/habit-tracker`](../../plugins/habit-tracker). Read its `index.js` top to bottom; it is commented to be read like a tutorial.

## How it works, in one minute

1. The app loads your `index.js` into an isolated JavaScript engine (JavaScriptCore, the engine in Safari). It starts empty: no network, no files, no shell, no timers.
2. Your code calls `notch.plugin({ render, actions })`.
3. The app calls **`render()`**. You return a description of the screen, built from a few elements (`ui.text`, `ui.button`, `ui.checkbox`, `ui.row`, …). The app draws it natively.
4. When the user presses a button, the app runs the matching function in **`actions`**, then calls `render()` again.
5. Anything beyond your own data (clipboard, opening links, running Shortcuts) needs a **permission** that you declare in `manifest.json` and that the user approves.

There is no state to manage: keep data in `notch.storage`, and `render()` always draws from it.

## What plugins can do today (API version 1)

- Draw lists, grids, rows and columns of text, icons, buttons, checkboxes and progress bars
- Keep their own data (up to 1 MB each)
- Have settings (text, toggle, number) that appear in Settings > Plugins
- Read and write the clipboard, open links, run Shortcuts (with permission)
- Show a toast

## What they can't do (yet)

Plugins can't type into the notch (the notch can't take keyboard focus; use [preferences](02-manifest.md#preferences) for text input), use the network, read files, run timers, or reach the built-in tools such as window snapping or the mixer. Those arrive as new permissions in later API versions; see [the roadmap](06-publishing.md#roadmap).
