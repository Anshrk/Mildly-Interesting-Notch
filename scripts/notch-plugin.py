#!/usr/bin/env python3
"""Tools for writing Mildly Interesting Notch plugins.

  notch-plugin.py new <id>          create a plugin folder from the template
  notch-plugin.py validate <dir> [--strict]   check manifest.json and the entry file (same rules as the app;
                                    warnings are advice, --strict makes them fail like the store does)
  notch-plugin.py install <dir>     validate, then copy into the app's Plugins folder
  notch-plugin.py check-all <dir>   validate every plugin folder inside <dir>, strictly (used by CI)

Python 3 only, no packages. Exit status is 0 when everything is valid.
"""
import json, os, re, shutil, sys

API_VERSION = 1
PERMISSIONS = {"clipboard.read", "clipboard.write", "system.openURL", "system.shortcuts"}
UI_TYPES = {"column", "row", "grid", "text", "icon", "button", "checkbox", "progress", "divider", "spacer", "scroll"}
MAX_SOURCE = 512 * 1024
MAX_FOLDER = 5 * 1024 * 1024
APP_PLUGINS = os.path.expanduser(
    "~/Library/Containers/mildlyinteresting.notch/Data/Library/Application Support/boringNotch/Plugins")
HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "..", "plugins", "template")


def strip_comments(src):
    """Removes // and /* */ comments so they don't trigger the code checks (rough, but good enough for warnings)."""
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    return re.sub(r"(?m)^\s*//.*$|(?<=[;{}),\s])//[^'\"\n]*$", "", src)


def validate(folder):
    """Returns (errors, warnings). Errors are rules the app enforces; warnings are advice
    (and store reviewers' rules) that don't stop a plugin from running."""
    problems, warnings = [], []
    path = os.path.join(folder, "manifest.json")
    if not os.path.isfile(path):
        return ["manifest.json is missing"], []
    try:
        m = json.load(open(path))
    except ValueError as e:
        return [f"manifest.json is not valid JSON: {e}"], []
    if not isinstance(m, dict):
        return ["manifest.json must be an object"], []

    def text(key, lo, hi):
        v = m.get(key)
        if not isinstance(v, str) or not (lo <= len(v.strip() if key == "name" else v) <= hi):
            problems.append(f'"{key}" must be text of {lo} to {hi} characters')

    pid = m.get("id")
    if not isinstance(pid, str) or not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", pid) or len(pid) > 50:
        problems.append('"id" must be lowercase letters, numbers and dashes, like "habit-tracker"')
    elif os.path.basename(os.path.normpath(folder)) != pid:
        problems.append(f'the folder is named "{os.path.basename(os.path.normpath(folder))}" but "id" is "{pid}"; they must match')
    text("name", 1, 40); text("description", 1, 200); text("author", 1, 60)
    if not isinstance(m.get("version"), str) or not re.fullmatch(r"\d+\.\d+\.\d+", m["version"]):
        problems.append('"version" must look like 1.0.0')
    if type(m.get("apiVersion")) is not int or m.get("apiVersion") != API_VERSION:
        problems.append(f'"apiVersion" must be {API_VERSION}')

    main = m.get("main", "index.js")
    if not isinstance(main, str) or main.startswith("/") or ".." in main.split("/") or not main.endswith(".js"):
        problems.append('"main" must be a .js file inside the plugin folder')
        main = None

    perms = m.get("permissions", [])
    if not isinstance(perms, list):
        problems.append('"permissions" must be a list')
    else:
        for p in perms:
            if not isinstance(p, str) or p not in PERMISSIONS:
                problems.append(f'unknown permission "{p}". Known: {", ".join(sorted(PERMISSIONS))}')
        if len(set(map(repr, perms))) != len(perms):
            problems.append('"permissions" lists the same permission twice')

    seen = set()
    prefs = m.get("preferences", []) or []
    if not isinstance(prefs, list):
        problems.append('"preferences" must be a list')
        prefs = []
    for pref in prefs:
        if not isinstance(pref, dict):
            problems.append("each preference must be an object")
            continue
        name = pref.get("name")
        if not isinstance(name, str) or not re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_]*", name):
            problems.append(f"preference name {name!r} must be a plain identifier like \"habits\"")
            continue
        if name in seen:
            problems.append(f'preference "{name}" is listed twice')
        seen.add(name)
        if pref.get("type") not in ("text", "toggle", "number"):
            problems.append(f'preference "{name}" type must be text, toggle or number')
        if not pref.get("title"):
            problems.append(f'preference "{name}" needs a "title"')

    if main:
        entry = os.path.join(folder, main)
        if not os.path.isfile(entry):
            problems.append(f"{main} is missing")
        else:
            raw = open(entry, encoding="utf-8", errors="replace").read()
            src = strip_comments(raw)
            if len(src.encode()) > MAX_SOURCE:
                problems.append(f"{main} is larger than {MAX_SOURCE // 1024} KB")
            if "notch.plugin(" not in src:
                problems.append(f"{main} never calls notch.plugin({{ render() {{ ... }} }})")
            # Warn-level checks that catch the common mistakes of the built-in sandbox.
            for name, why in [("fetch", "fetch is not available (no network)"), ("require", "require is not available"),
                              ("setTimeout", "timers are not available; render again after an action instead"),
                              ("setInterval", "timers are not available"), ("XMLHttpRequest", "there is no network")]:
                if re.search(r"(?<![\w.])" + name + r"\b", src):
                    warnings.append(f"{main} uses {name}: {why}")
            used = {"clipboard.read": "notch.clipboard.read(", "clipboard.write": "notch.clipboard.write(",
                    "system.openURL": "notch.system.openURL(", "system.shortcuts": "notch.system.runShortcut("}
            for perm, call in used.items():
                if call in src and perm not in (perms if isinstance(perms, list) else []):
                    problems.append(f'{main} calls {call[:-1]} but "permissions" does not include "{perm}"')
                if perm in (perms if isinstance(perms, list) else []) and call not in src:
                    warnings.append(f'"permissions" includes "{perm}" but the code never uses it. Remove it (reviewers reject unused permissions)')

    def size_of(path):
        try:
            return os.path.getsize(path)
        except OSError:
            return 0
    size = sum(size_of(os.path.join(d, f)) for d, _, fs in os.walk(folder) for f in fs)
    if size > MAX_FOLDER:
        problems.append(f"the folder is larger than {MAX_FOLDER // 1024 // 1024} MB")
    return problems, warnings


def cmd_validate(folder, strict=False):
    """strict (used for store submissions) also fails on warnings."""
    problems, warnings = validate(folder)
    for p in problems:
        print(f"  ✗ {p}")
    for w in warnings:
        print(f"  ⚠ {w}")
    failed = bool(problems) or (strict and bool(warnings))
    print(("✗ invalid: " if failed else "✓ valid: ") + folder)
    return 1 if failed else 0


def main(argv):
    if len(argv) < 3:
        print(__doc__); return 2
    cmd, arg = argv[1], argv[2]
    if cmd == "validate":
        return cmd_validate(arg, strict="--strict" in argv)
    if cmd == "check-all":
        bad = 0
        for name in sorted(os.listdir(arg)):
            p = os.path.join(arg, name)
            if os.path.isdir(p) and os.path.exists(os.path.join(p, "manifest.json")) and name != "template":
                bad += cmd_validate(p, strict=True)
        return 1 if bad else 0
    if cmd == "install":
        if cmd_validate(arg):
            return 1
        dest = os.path.join(APP_PLUGINS, os.path.basename(os.path.normpath(arg)))
        os.makedirs(APP_PLUGINS, exist_ok=True)
        if os.path.exists(dest):
            shutil.rmtree(dest)
        shutil.copytree(arg, dest)
        print(f"Installed to {dest}\nOpen Settings > Plugins, press Reload Plugins, and turn it on.")
        return 0
    if cmd == "new":
        if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", arg):
            print("The id must be lowercase letters, numbers and dashes."); return 1
        if os.path.exists(arg):
            print(f"{arg} already exists."); return 1
        shutil.copytree(TEMPLATE, arg)
        path = os.path.join(arg, "manifest.json")
        text = open(path).read().replace("my-plugin", arg).replace("My Plugin", arg.replace("-", " ").title())
        open(path, "w").write(text)
        print(f"Created {arg}/. Edit index.js, then: notch-plugin.py install {arg}")
        return 0
    print(__doc__); return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
