# 01 Quickstart: your first plugin in 10 minutes

You need the app, a text editor and Python 3 (already on a Mac with the Command Line Tools). You don't need Xcode.

## 1. Turn plugins on

Open **Settings > Plugins** and switch on **Enable plugins**.

## 2. Create a plugin

From the project folder (or wherever you keep `scripts/notch-plugin.py`):

```sh
python3 scripts/notch-plugin.py new coffee-counter
```

This makes `coffee-counter/` from the template with two files:

```
coffee-counter/
  manifest.json   who it is and what it needs
  index.js        what it does
```

## 3. Read the code

`index.js`:

```js
notch.plugin({
  render: function () {
    var count = notch.storage.get('count', 0);
    return ui.row([
      ui.text('Count: ' + count, { style: 'title' }),
      ui.spacer(),
      ui.button('+1', 'add', { icon: 'plus' }),
      ui.button('Reset', 'reset', { color: 'orange' })
    ]);
  },
  actions: {
    add:   function () { notch.storage.set('count', notch.storage.get('count', 0) + 1); },
    reset: function () { notch.storage.remove('count'); }
  }
});
```

- `render` returns what to draw. It runs again after every action.
- `ui.button('+1', 'add')` makes a button that runs `actions.add` when pressed.
- `notch.storage` keeps data between runs. It survives quitting the app.

## 4. Check and install it

```sh
python3 scripts/notch-plugin.py validate coffee-counter
python3 scripts/notch-plugin.py install coffee-counter
```

`validate` uses the same rules as the app and tells you what is wrong in plain words. `install` copies the folder into the app. (Or use **Install Plugin…** in Settings and choose the folder.)

## 5. Turn it on

In **Settings > Plugins** press **Reload Plugins** and switch your plugin on. A **Plugins** tab appears in the notch. Open the notch, choose the tab, then your plugin.

## 6. Change something and see it

Edit `index.js`, run `install` again, press **Reload Plugins**, and reopen the plugin. The loop is: edit, install, reload.

## 7. Add a setting

The notch can't take typing, so text input lives in Settings. Add to `manifest.json`:

```json
"preferences": [
  { "name": "label", "title": "Label", "type": "text", "default": "Cups" }
]
```

Use it in `render`: `ui.text(notch.preferences.label + ': ' + count)`. It appears under your plugin in Settings > Plugins.

## 8. Ask for a permission

To copy the count to the clipboard, add `"permissions": ["clipboard.write"]` to the manifest, then:

```js
actions: { copy: function () { notch.clipboard.write('Cups: ' + notch.storage.get('count', 0)); notch.toast('Copied'); } }
```

The user sees "Put text on your clipboard" and approves when turning it on. `validate` warns if you use a call without declaring its permission, or declare one you never use.

## Next

[API reference](03-api-reference.md) · [Cookbook](04-cookbook.md) · [Publishing](06-publishing.md)
