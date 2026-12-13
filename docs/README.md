# Documentation

These docs are for working on Mildly Interesting Notch yourself, without an AI assistant. They describe what the code actually does, where things are, how to change them, and what went wrong before and how it was fixed.

The project started as a copy of [Boring Notch](https://github.com/TheBoredTeam/boring.notch). Parts of it (music, shelf, calendar, battery, the notch window itself) came from there and are documented here more briefly. The features added since (notes, window snapping, screenshots, recording, volume mixer, camera controls) are documented in full.

## Reading order

| If you want to... | Read |
| --- | --- |
| Build and run the app for the first time | [01 Getting started](01-getting-started.md) |
| Understand how the pieces fit together | [02 Architecture](02-architecture.md) |
| Add or change something | [03 Recipes](03-recipes.md) |
| Know how one specific feature works | [04 Features](04-features.md) |
| Understand permissions, signing, the sandbox | [05 Permissions and signing](05-permissions-and-signing.md) |
| Publish a new version | [06 Releasing](06-releasing.md) |
| Fix something that is broken | [07 Troubleshooting](07-troubleshooting.md) |
| Know why it was built this way | [08 Decisions](08-decisions.md) |
| Learn the Swift and macOS concepts used | [09 Learning](09-learning.md) |

## Three things worth knowing before anything else

1. **The app is two programs.** The main app is sandboxed, which limits what it may touch. A small helper program inside the app bundle is not sandboxed and does the things the sandbox forbids (controlling other apps' windows, reading process data, per-app volume). They talk over XPC. Details in [02 Architecture](02-architecture.md).
2. **Permissions are tied to how the app is signed.** If you sign with a different certificate, macOS forgets every permission you granted. See [05 Permissions and signing](05-permissions-and-signing.md).
3. **The README is the progress tracker.** Its checklist says what is done, built-but-untested, and not started. Keep it current when you change things.

## Keeping these docs true

When you change behavior, change the matching doc in the same commit. Docs that describe code that no longer exists are worse than no docs. If you find something here that is wrong, fix it.
