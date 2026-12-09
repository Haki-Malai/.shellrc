#!/usr/bin/env python3
"""Install the user's portable window layout in a Plasma 6 session."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time

SOURCE = Path(__file__).resolve().parent
PROFILE = SOURCE.parents[1] / "shared/.config/vorssaint/settings.plist"
PLUGIN = "shellrc-window-layout"
PREFIX = "shellrc-layout-"
STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / PLUGIN
PACKAGE = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "kwin/scripts" / PLUGIN
ACCEL = ("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel")
SCRIPTING = ("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting")
KWIN = ("org.kde.KWin", "/KWin", "org.kde.KWin")

# macOS virtual key codes in the profile, translated to Qt key sequences.
KEYS = {2: "D", 3: "F", 5: "G", 8: "C", 14: "E", 15: "R", 16: "Y", 17: "T",
        21: "4", 31: "O", 32: "U", 34: "I", 36: "Return", 37: "L", 38: "J", 40: "K",
        51: "Backspace", 123: "Left", 124: "Right", 125: "Down", 126: "Up"}
QT_KEYS = {"Backspace": 0x01000003, "Return": 0x01000004, "Left": 0x01000012,
           "Up": 0x01000013, "Right": 0x01000014, "Down": 0x01000015}
MODS = {"control": ("Ctrl", 0x04000000), "option": ("Alt", 0x08000000),
        "shift": ("Shift", 0x02000000), "command": ("Meta", 0x10000000)}


def profile():
    with PROFILE.open("rb") as stream:
        settings = plistlib.load(stream)["settings"]
    bindings, sequences = {}, {}
    script = (SOURCE / "layout.js").read_text()
    shortcuts = {key.removeprefix("windowLayoutShortcut"): value for key, value in settings.items()
                 if key.startswith("windowLayoutShortcut") and isinstance(value, str) and value != "none"}
    # These two custom placements are script links in Vorssaint and native rectangles in KWin.
    row_keys = json.loads(settings.get("commandBarRowShortcuts", "{}"))
    destinations = {"~/.local/share/shellrc-window-layout/top-center": "TopCenterQuarter",
                    "~/.local/share/shellrc-window-layout/bottom-center": "BottomCenterQuarter"}
    for link in json.loads(settings.get("commandBarLinks", b"[]")):
        name = destinations.get(link.get("destination"))
        chord = row_keys.get("link." + link["id"])
        if name and chord and link.get("runsDirectly") and settings.get("featureAvailable.commandBar"):
            shortcuts[name] = chord
    for name, value in shortcuts.items():
        modifiers, code = value.split(":")
        label = KEYS[int(code)]
        qt = ord(label) if len(label) == 1 else QT_KEYS[label]
        parts = []
        for modifier in modifiers.split("+"):
            token, flag = MODS[modifier]
            parts.append(token)
            qt |= flag
        if qt in sequences.values():
            raise ValueError(f"duplicate shortcut for {name}")
        bindings[name] = "+".join(parts + [label])
        sequences[name] = qt
    margin = float(settings["windowLayoutMarginPercent"]) / 100
    source = f"const bindings = {json.dumps(bindings)};\nconst margin = {margin};\n" + script
    return source.encode(), sequences


def atomic(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write(content)
    os.replace(out.name, path)


def save(state):
    atomic(STATE / "state.json", json.dumps(state, indent=2).encode())


def call(destination, method, *args):
    cmd = ["busctl", "--user", "--json=short", "--timeout=5s"]
    if destination == KWIN and method == "reconfigure":
        cmd.append("--expect-reply=no")
    cmd.extend(["call", *destination, method])
    raw = subprocess.check_output(cmd + list(map(str, args)), text=True)
    data = json.loads(raw)["data"] if raw.strip() else []
    return data[0] if data else None


def owners(key):
    rows = call(ACCEL, "globalShortcutsByKey", "(ai)(i)", 4, key, 0, 0, 0, 0)
    result = []
    for action, title, component, app, context, *_ in rows:
        if context and context != "default":
            component += "|" + context
        result.append([component, action, app, title])
    return result


def keys(action):
    # Each QKeySequence is a struct around four Qt key integers.
    rows = call(ACCEL, "shortcutKeys", "as", 4, *action)
    return sorted(row[0] for row in rows if any(row[0]))


def set_keys(action, sequences):
    args = [4, *action, len(sequences)]
    for sequence in sequences:
        args.extend([len(sequence), *sequence])
    call(ACCEL, "setForeignShortcutKeys", "asa(ai)", *args)
    if keys(action) != sorted(sequences):
        raise RuntimeError(f"KDE did not accept the requested shortcuts for {action[:2]}")


def displace(state, key, name):
    sequence = [key, 0, 0, 0]
    for action in owners(key):
        if action[:2] == ["kwin", PREFIX + name]:
            continue
        before = keys(action)
        if sequence not in before:
            raise RuntimeError(f"shortcut owner changed during setup: {action[:2]}")
        after = [item for item in before if item != sequence]
        state["displaced"].append(dict(action=action, before=before, after=after, key=key))
        save(state)
        set_keys(action, after)


def restore(state):
    # Reverse removal order when several managed chords came from the same action.
    while state["displaced"]:
        entry = state["displaced"][-1]
        action = entry["action"]
        current = keys(action)
        component = action[0].split("|")[0]
        registered = call(ACCEL, "allActionsForComponent", "as", 4, component, "", "", "")
        present = any(row[1] == action[1] for row in registered)
        if present and current == entry["after"] and not owners(entry["key"]):
            set_keys(action, entry["before"])
        elif current != entry["before"]:
            print("Kept newer shortcut configuration for", action[:2], file=sys.stderr)
        state["displaced"].pop()
        save(state)


def config(group, key):
    return ["--file", "kwinrc", "--group", group, "--key", key]


def read_config(group, key):
    return subprocess.check_output(["kreadconfig6", *config(group, key),
                                    "--default", "__unset__"], text=True).strip()


def write_config(group, key, value):
    arg = ["--delete"] if value == "__unset__" else [value]
    subprocess.run(["kwriteconfig6", *config(group, key), *arg], check=True)


def unload():
    if call(SCRIPTING, "isScriptLoaded", "s", PLUGIN):
        call(SCRIPTING, "unloadScript", "s", PLUGIN)
        for _ in range(50):
            if not call(SCRIPTING, "isScriptLoaded", "s", PLUGIN):
                return
            time.sleep(0.1)
        raise RuntimeError("KWin did not unload the tiling script")


def undo(state, pause=True):
    if state.get("managed"):
        state.update(complete=False, undo_pending=True, paused=pause)
        save(state)
        write_config("Plugins", PLUGIN + "Enabled", "false")
        unload()
        for name in state["managed"]:
            call(ACCEL, "unregister", "ss", "kwin", PREFIX + name)
        for key, old in state["edges"].items():
            if read_config("Windows", key) == "true":
                write_config("Windows", key, old)
        call(KWIN, "reconfigure")
        restore(state)
    state.update(managed=[], edges={}, complete=False, paused=pause, undo_pending=False)
    save(state)


def install(state, source, sequences):
    metadata = (SOURCE / "metadata.json").read_bytes()
    entrypoint = PACKAGE / "contents/code/main.js"
    files = {PACKAGE / "metadata.json": metadata, entrypoint: source}
    identical = all(path.is_file() and path.read_bytes() == data for path, data in files.items())
    if identical and state.get("complete"):
        return
    # Confirm that both services answer before changing any KDE preferences.
    call(SCRIPTING, "isScriptLoaded", "s", PLUGIN)
    call(ACCEL, "getComponent", "s", "kwin")
    if state.get("managed"):
        undo(state, pause=False)
    elif PACKAGE.exists() and "managed" not in state and not identical:
        raise RuntimeError(f"package directory already exists: {PACKAGE}")
    state.update(managed=list(sequences), displaced=[], edges={}, paused=False, complete=False)
    save(state)
    try:
        for path, data in files.items():
            atomic(path, data)
        for key in ("ElectricBorderTiling", "ElectricBorderMaximize"):
            previous = read_config("Windows", key)
            if previous not in ("true", "__unset__"):  # Both are on by default.
                state["edges"][key] = previous
                save(state)
                write_config("Windows", key, "true")
        for name, key in sequences.items():
            displace(state, key, name)
        write_config("Plugins", PLUGIN + "Enabled", "true")
        call(KWIN, "reconfigure")
        # A running KWin may not discover a newly installed package on reconfigure.
        if not call(SCRIPTING, "isScriptLoaded", "s", PLUGIN):
            call(SCRIPTING, "loadScript", "ss", entrypoint, PLUGIN)
        call(SCRIPTING, "start")
        for _ in range(50):
            actions = call(ACCEL, "allActionsForComponent", "as", 4, "kwin", "", "", "")
            ids = {action[1] for action in actions}
            if all(PREFIX + name in ids for name in sequences):
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("KWin did not register the layout shortcuts")
        for name, key in sequences.items():
            action = ["kwin", PREFIX + name, "", ""]
            if not any(owner[:2] == action[:2] for owner in owners(key)):
                set_keys(action, [[key, 0, 0, 0]])
        state["complete"] = True
        save(state)
    except Exception:
        undo(state, pause=False)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["auto", "apply", "undo"])
    mode = parser.parse_args().mode
    kde = "KDE" in os.environ.get("XDG_CURRENT_DESKTOP", "").split(":")
    if not kde or os.environ.get("KDE_SESSION_VERSION") != "6" or os.getenv("SSH_CONNECTION"):
        if mode == "auto":
            return
        raise RuntimeError("run this command inside your Plasma 6 desktop session")
    STATE.mkdir(parents=True, exist_ok=True, mode=0o700)
    with (STATE / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        path = STATE / "state.json"
        state = json.loads(path.read_text()) if path.exists() else {}
        if mode == "auto" and state.get("paused") and not state.get("undo_pending"):
            return
        for tool in ("busctl", "kreadconfig6", "kwriteconfig6"):
            if not shutil.which(tool):
                raise RuntimeError(f"{tool} is required")
        if state.get("undo_pending"):
            undo(state, pause=state["paused"])
            if mode == "auto" and state["paused"]:
                return
        if mode == "undo":
            undo(state)
        else:
            install(state, *profile())


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"shellrc window layout: {error}")
