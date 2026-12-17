# 06 Publishing to the store

The store is the [`plugins/`](../../plugins) folder of this repository plus a listing on the website. Plugins are reviewed through pull requests, like Raycast's extensions repository. The app itself never downloads anything: you install by choosing a folder (or `notch-plugin.py install`).

## Before you submit

1. `python3 scripts/notch-plugin.py validate plugins/<id> --strict` passes. Plain `validate` only fails on rules the app enforces; `--strict` also fails on warnings (unused permissions, `fetch`/timers in code), which is what CI and reviewers apply.
2. The plugin has these files:
   - `manifest.json` and `index.js`
   - `README.md`: what it does, what each permission is for, and a screenshot or GIF (see [`scripts/make-gif.sh`](../03-recipes.md))
3. The `id` is yours to keep: descriptive, not generic (`pomodoro-focus`, not `timer`) and not impersonating a brand.
4. Code is readable. No minified or obfuscated JavaScript.
5. You tried it with a fresh install and, where you can, with no permissions granted.

## Submit

1. Fork the repository.
2. Add your folder at `plugins/<id>/`.
3. Open a pull request titled `Add <name> plugin`. Fill in the checklist below.
4. CI runs `notch-plugin.py check-all plugins`. Fix anything it reports.
5. A maintainer reviews. Expect questions about permissions.
6. When merged, the plugin appears in the store listing.

### To update a plugin

Raise `version`, change the files, open a PR. Explain the change in the PR. Adding a permission needs extra justification, since it forces every user to approve again.

## Review checklist

- [ ] Passes `validate`
- [ ] `id` matches the folder, `version` is raised on updates
- [ ] Description matches what the code does
- [ ] Each permission is used, and the README says why
- [ ] No obfuscation, no hidden URLs, no data written anywhere except `notch.storage`
- [ ] `openURL` targets are fixed or user-chosen in preferences, not built from unvalidated data
- [ ] Doesn't copy a brand's name or look
- [ ] Renders sensibly with no data (empty state) and with long text
- [ ] Fits the notch (about 360 × 120 pt), long lists use `ui.scroll`
- [ ] Has a README with a screenshot or GIF
- [ ] Licensed in a way that allows redistribution (MIT is the usual choice). Add a `LICENSE` file if it isn't the repository's license

## Naming and quality bar

- Name says what it does. Description is one sentence in plain language.
- Icons are SF Symbols that match the purpose.
- Prefer `preferences` to hard-coded values, so people can customize without editing code.
- Keep `render()` quick. It runs after every press.

## Roadmap

API version 1 is deliberately small. Candidates for later versions, each as a new permission so existing plugins stay safe:

- Calling the app's own tools (window snapping, screenshots, recording, the mixer, notes)
- A background tick for timers and live widgets
- Opt-in, user-controlled network access for specific domains
- A text-input element backed by a small popover
- Plugin commands bound to global shortcuts
- A browsable in-app store (optional, off by default, to keep the app offline by default)

Ideas and requests belong in a pull request that edits this list.
