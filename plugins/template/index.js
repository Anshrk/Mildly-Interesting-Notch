// A counter. Replace this with your idea.
// Docs: docs/plugins/README.md

notch.plugin({
  // Describe what to draw. The app calls this again after every action.
  render: function () {
    var count = notch.storage.get('count', 0);
    return ui.row([
      ui.text('Count: ' + count, { style: 'title' }),
      ui.spacer(),
      ui.button('+1', 'add', { icon: 'plus' }),
      ui.button('Reset', 'reset', { color: 'orange' })
    ]);
  },

  // Runs when a button with that action name is pressed.
  actions: {
    add: function () { notch.storage.set('count', notch.storage.get('count', 0) + 1); },
    reset: function () { notch.storage.remove('count'); }
  }
});
