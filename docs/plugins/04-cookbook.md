# 04 Cookbook

Copy, then change. Each recipe is a complete `index.js`.

## A counter

```js
notch.plugin({
  render: function () {
    return ui.row([
      ui.text('Count: ' + notch.storage.get('n', 0), { style: 'title' }),
      ui.spacer(),
      ui.button('+', 'inc'), ui.button('−', 'dec')
    ]);
  },
  actions: {
    inc: function () { notch.storage.set('n', notch.storage.get('n', 0) + 1); },
    dec: function () { notch.storage.set('n', notch.storage.get('n', 0) - 1); }
  }
});
```

## A launcher of links (permission `system.openURL`)

```js
var LINKS = [
  { name: 'Lichess', url: 'https://lichess.org', icon: 'crown' },
  { name: 'Mail', url: 'mailto:', icon: 'envelope' },
  { name: 'Settings', url: 'x-apple.systempreferences:', icon: 'gearshape' }
];
notch.plugin({
  render: function () {
    return ui.grid(LINKS.map(function (l) {
      return ui.button(l.name, 'open', { icon: l.icon, arg: l.url, style: 'fill' });
    }), { columns: 3 });
  },
  actions: { open: function (url) { notch.system.openURL(url); } }
});
```

Manifest: `"permissions": ["system.openURL"]`.

## Run Shortcuts from the notch (permission `system.shortcuts`)

The names come from a preference so users can change them without editing code.

```js
notch.plugin({
  render: function () {
    var names = notch.preferences.shortcuts.split(',').map(function (s) { return s.trim(); }).filter(Boolean);
    return ui.grid(names.map(function (n) { return ui.button(n, 'run', { arg: n, style: 'fill' }); }), { columns: 3 });
  },
  actions: { run: function (name) { notch.system.runShortcut(name); notch.toast('Running ' + name); } }
});
```

Manifest preference: `{ "name": "shortcuts", "title": "Shortcut names", "type": "text", "default": "Focus, Night mode" }`.

## A snippet board (permission `clipboard.write`)

```js
notch.plugin({
  render: function () {
    var items = notch.preferences.snippets.split('|').map(function (s) { return s.trim(); }).filter(Boolean);
    return ui.scroll(items.map(function (s) { return ui.button(s, 'copy', { arg: s, icon: 'doc.on.doc' }); }));
  },
  actions: { copy: function (text) { notch.clipboard.write(text); notch.toast('Copied'); } }
});
```

## A to-do list with checkboxes

```js
notch.plugin({
  render: function () {
    var todos = notch.storage.get('todos', []);
    var prefs = notch.preferences.items.split(',').map(function (s) { return s.trim(); }).filter(Boolean);
    return ui.scroll(prefs.map(function (item) {
      return ui.checkbox(item, todos.indexOf(item) !== -1, 'toggle', { arg: item });
    }));
  },
  actions: {
    toggle: function (item) {
      var todos = notch.storage.get('todos', []);
      var i = todos.indexOf(item);
      if (i === -1) todos.push(item); else todos.splice(i, 1);
      notch.storage.set('todos', todos);
    }
  }
});
```

## A timer without timers

There are no `setTimeout`/`setInterval`, but you can measure time with `Date.now()` and let the user's presses trigger redraws.

```js
notch.plugin({
  render: function () {
    var start = notch.storage.get('start', null);
    if (start === null) return ui.button('Start focus', 'start', { icon: 'play.fill' });
    var mins = Math.floor((Date.now() - start) / 60000);
    return ui.row([ui.text('Focusing for ' + mins + ' min', { style: 'title' }), ui.spacer(),
                   ui.button('Done', 'stop', { icon: 'stop.fill', color: 'orange' })]);
  },
  actions: {
    start: function () { notch.storage.set('start', Date.now()); },
    stop: function () { notch.toast('Focused ' + Math.floor((Date.now() - notch.storage.get('start')) / 60000) + ' min'); notch.storage.remove('start'); }
  }
});
```

The number updates when the plugin redraws (opening it, pressing anything). A background-ticking widget isn't possible in API version 1.

## A settings-driven dashboard (no code changes needed by users)

Put everything the user might want to change in `preferences`, keep the code generic. Users then configure the plugin in Settings and never touch JavaScript.

## Patterns worth copying

- **Always give `get` a fallback**: `notch.storage.get('log', {})`.
- **Draw from storage in `render`, mutate in actions.** Never keep state in JavaScript variables: the engine may be restarted.
- **Cap lists** (`.slice(0, 8)`) and old data (the habit tracker keeps 90 days).
- **Handle empty states** with a friendly `ui.text`.
- **Use local time** for dates; `toISOString()` is UTC and flips the day early in the evening in some timezones.
