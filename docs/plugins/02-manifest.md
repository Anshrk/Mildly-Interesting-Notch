# 02 Manifest

`manifest.json` sits in the plugin's folder. The folder name must equal `id`.

```json
{
  "id": "habit-tracker",
  "name": "Habit Tracker",
  "version": "1.0.0",
  "description": "Tick off daily habits from the notch and keep your streaks.",
  "author": "Your name",
  "apiVersion": 1,
  "icon": "checkmark.seal",
  "main": "index.js",
  "permissions": ["clipboard.write"],
  "preferences": [
    { "name": "habits", "title": "Habits", "type": "text", "default": "Read, Run", "description": "Comma separated" }
  ]
}
```

## Fields

| Field | Required | Rules |
|---|---|---|
| `id` | yes | Lowercase letters, numbers and single dashes (`habit-tracker`). At most 50 characters. Must equal the folder name. Never changes after release: it names the plugin's data. |
| `name` | yes | 1 to 40 characters. Shown in the launcher and Settings. |
| `version` | yes | `major.minor.patch`, like `1.2.0`. Raise it on every release. |
| `description` | yes | 1 to 200 characters, one sentence. |
| `author` | yes | 1 to 60 characters. |
| `apiVersion` | yes | `1`. The app refuses plugins made for a different API version. |
| `icon` | no | An [SF Symbol](https://developer.apple.com/sf-symbols/) name, such as `star`, `bolt.fill`, `timer`. Default `puzzlepiece.extension`. |
| `main` | no | The JavaScript file, default `index.js`. A `.js` file inside the folder, no `..`, no absolute paths. 512 KB at most. |
| `permissions` | no | A list from [the permission table](05-permissions-and-security.md#permissions). Ask for the least you need. |
| `preferences` | no | Settings the user edits in Settings > Plugins. |

The whole folder can be 5 MB at most.

## Preferences

Each preference has `name`, `title`, `type`, optional `default` and `description`.

| `type` | In the app | In your code (`notch.preferences.<name>`) |
|---|---|---|
| `text` | A text field | a string |
| `toggle` | A switch | `true` or `false` |
| `number` | A text field of digits | a number (0 if not a number) |

`default` is always written as a string: `"true"`, `"5"`. Read preferences inside `render` and actions. They are refreshed before each call, so changes in Settings show up the next time the plugin draws.

## Updating a plugin

Raise `version` and install again. Your stored data is kept. If the new version asks for **more permissions**, the app turns the plugin off until the user approves again.
