// Habit Tracker: a small example plugin. Read it top to bottom; it uses most of the API.
//
// Data model: notch.storage holds one object, { "2026-12-17": ["Read", "Exercise"], ... },
// the habits completed on each day.

// --- Helpers (plain JavaScript, nothing special) ---------------------------------------------

function dayKey(date) {
  // Local date as YYYY-MM-DD. toISOString() would use UTC and shift the day near midnight.
  var m = String(date.getMonth() + 1).padStart(2, '0');
  var d = String(date.getDate()).padStart(2, '0');
  return date.getFullYear() + '-' + m + '-' + d;
}

function daysAgo(n) {
  var date = new Date();
  date.setDate(date.getDate() - n);
  return date;
}

function habitList() {
  // notch.preferences.habits is the text the user typed in Settings > Plugins.
  return String(notch.preferences.habits || '')
    .split(',')
    .map(function (h) { return h.trim(); })
    .filter(function (h) { return h.length > 0; })
    .slice(0, 8);
}

function loadLog() { return notch.storage.get('log', {}); }

function done(log, habit, key) { return (log[key] || []).indexOf(habit) !== -1; }

function streak(log, habit) {
  // Days in a row ending today. If today is not done yet, count from yesterday so the
  // streak does not show 0 every morning.
  var n = done(log, habit, dayKey(daysAgo(0))) ? 0 : 1;
  var count = 0;
  while (done(log, habit, dayKey(daysAgo(n)))) { count++; n++; }
  return count;
}

// --- The plugin ------------------------------------------------------------------------------

notch.plugin({
  // render() returns what to draw. The app calls it again after every action.
  render: function () {
    var log = loadLog();
    var habits = habitList();
    var today = dayKey(daysAgo(0));

    if (habits.length === 0) {
      return ui.text('No habits yet. Add some in Settings > Plugins > Habit Tracker.', { style: 'caption' });
    }

    var finished = habits.filter(function (h) { return done(log, h, today); }).length;

    var rows = habits.map(function (habit) {
      var s = streak(log, habit);
      // The last 7 days as small dots, oldest first.
      var dots = [];
      for (var i = 6; i >= 0; i--) {
        dots.push(ui.icon(done(log, habit, dayKey(daysAgo(i))) ? 'circle.fill' : 'circle',
          { size: 7, color: done(log, habit, dayKey(daysAgo(i))) ? 'green' : 'gray' }));
      }
      return ui.row([
        ui.checkbox(habit, done(log, habit, today), 'toggle', { arg: habit }),
        ui.spacer(),
        ui.row(dots, { spacing: 3 }),
        ui.text(s > 0 ? s + 'd' : '', { style: 'caption', color: 'orange' })
      ]);
    });

    return ui.column([
      ui.row([
        ui.text(finished + ' of ' + habits.length + ' done today', { style: 'caption' }),
        ui.progress(finished / habits.length, { color: 'green' })
      ]),
      ui.scroll(rows, { spacing: 5 })
    ], { spacing: 6 });
  },

  // actions run when a button or checkbox with that action name is pressed.
  actions: {
    toggle: function (habit) {
      var log = loadLog();
      var key = dayKey(daysAgo(0));
      var list = log[key] || [];
      var at = list.indexOf(habit);
      if (at === -1) { list.push(habit); } else { list.splice(at, 1); }
      log[key] = list;

      // Keep 90 days so storage stays small.
      Object.keys(log).sort().slice(0, -90).forEach(function (k) { delete log[k]; });

      notch.storage.set('log', log);
      // No need to call notch.refresh(): the app re-renders after an action.
    }
  }
});
