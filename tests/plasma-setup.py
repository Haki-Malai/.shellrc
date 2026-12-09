"""Exercise the actual install/undo code with isolated KWin and KGlobalAccel state."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("setup", ROOT / "desktop/plasma6/setup.py")
setup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup)


class PlasmaSetup(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = Path(temp.name)
        self.source, self.sequences = setup.profile()
        self.sequence = [self.sequences["CenterHalf"], 0, 0, 0]
        self.terminal = ("org.kde.konsole.desktop", "_launch")
        self.other = [12345, 6789, 0, 0]
        self.shortcuts = {self.terminal: sorted([self.sequence, self.other])}
        self.conf = {("Windows", "ElectricBorderTiling"): "false"}
        self.loaded = False
        for mock in (
            patch.object(setup, "STATE", base), patch.object(setup, "PACKAGE", base / "package"),
            patch.object(setup.subprocess, "check_output", self.reply),
            patch.object(setup, "read_config", lambda g, k: self.conf.get((g, k), "__unset__")),
            patch.object(setup, "write_config", lambda g, k, v: self.conf.update({(g, k): v})),
        ):
            mock.start()
            self.addCleanup(mock.stop)

    def reply(self, cmd, text):
        service, _, _, method, *args = cmd[cmd.index("call") + 1:]
        if method == "reconfigure":
            self.assertIn("--expect-reply=no", cmd)
        result = None
        if service == "org.kde.KWin":
            if method == "loadScript":
                entrypoint = setup.PACKAGE / "contents/code/main.js"
                self.assertEqual(args, ["ss", str(entrypoint), setup.PLUGIN])
                self.assertEqual(entrypoint.read_bytes(), self.source)
                self.assertFalse(self.loaded)
                self.loaded = True
                result = 0
            elif method == "start":
                self.assertTrue(self.loaded, "KWin can only start a loaded script")
                for name, key in self.sequences.items():
                    self.shortcuts["kwin", setup.PREFIX + name] = [[key, 0, 0, 0]]
            elif method == "isScriptLoaded":
                result = self.loaded
            elif method == "unloadScript":
                self.loaded = False
            else:
                self.assertEqual(method, "reconfigure")
        elif method == "getComponent":
            result = "/component/kwin"
        elif method == "globalShortcutsByKey":
            signature, count, key, *tail = args
            self.assertEqual((signature, count, tail), ("(ai)(i)", "4", ["0"] * 4))
            sequence = [int(key), 0, 0, 0]
            result = [[action, "", component, "", "default", "", [], []]
                      for (component, action), keys in self.shortcuts.items() if sequence in keys]
        elif method == "shortcutKeys":
            result = [[seq] for seq in self.shortcuts.get(tuple(args[2:4]), [])]
        elif method == "setForeignShortcutKeys":
            self.assertEqual(args[:2], ["asa(ai)", "4"])
            count = int(args[6])
            values = list(map(int, args[7:]))
            self.assertEqual(len(values), count * 5)
            self.assertEqual(values[::5], [4] * count)
            self.shortcuts[tuple(args[2:4])] = [values[i+1:i+5] for i in range(0, len(values), 5)]
        elif method == "allActionsForComponent":
            result = [[c, a, "", ""] for c, a in self.shortcuts if c == args[2]]
        elif method == "unregister":
            result = self.shortcuts.pop(tuple(args[1:]), None) is not None
        else:
            self.fail(method)
        return json.dumps({"data": [] if result is None else [result]})

    def test_apply_repeat_and_undo(self):
        state = {}
        setup.install(state, self.source, self.sequences)
        self.assertTrue(state["complete"])
        self.assertEqual(self.shortcuts[self.terminal], [self.other])
        self.assertEqual(state["displaced"][0]["before"], sorted([self.other, self.sequence]))
        with patch.object(setup, "call", side_effect=AssertionError("unexpected D-Bus call")):
            setup.install(state, self.source, self.sequences)
        setup.undo(state)
        self.assertTrue(state["paused"])
        self.assertFalse(self.loaded)
        self.assertEqual(self.shortcuts, {self.terminal: sorted([self.other, self.sequence])})
        self.assertEqual(self.conf["Windows", "ElectricBorderTiling"], "false")
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "KDE", "KDE_SESSION_VERSION": "6",
                                     "SSH_CONNECTION": ""}), patch.object(sys, "argv", ["setup", "auto"]):
            setup.main()
        self.assertFalse(self.loaded)

    def test_undo_keeps_later_edits(self):
        state = {}
        setup.install(state, self.source, self.sequences)
        self.shortcuts[self.terminal] = [[2026, 0, 0, 0]]
        setup.undo(state)
        self.assertEqual(self.shortcuts[self.terminal], [[2026, 0, 0, 0]])

    def test_auto_finishes_interrupted_undo_without_reinstalling(self):
        state = {}
        setup.install(state, self.source, self.sequences)
        with patch.object(setup, "unload", side_effect=RuntimeError("session ended")):
            with self.assertRaisesRegex(RuntimeError, "session ended"):
                setup.undo(state)
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "KDE", "KDE_SESSION_VERSION": "6",
                                     "SSH_CONNECTION": ""}), patch.object(sys, "argv", ["setup", "auto"]):
            with patch.object(setup.shutil, "which", return_value="/usr/bin/stub"):
                setup.main()
        saved = json.loads((setup.STATE / "state.json").read_text())
        self.assertTrue(saved["paused"])
        self.assertFalse(saved["undo_pending"])
        self.assertEqual(self.shortcuts[self.terminal], sorted([self.other, self.sequence]))

    def test_failure_after_displacement_rolls_back(self):
        state = {}
        original = setup.call

        def fail_start(dest, method, *args):
            if method == "start":
                raise RuntimeError("simulated failure")
            return original(dest, method, *args)

        with patch.object(setup, "call", fail_start), self.assertRaisesRegex(RuntimeError, "simulated"):
            setup.install(state, self.source, self.sequences)
        self.assertFalse(state["complete"])
        self.assertFalse(state["paused"])
        self.assertEqual(self.shortcuts[self.terminal], sorted([self.other, self.sequence]))
        setup.install(state, self.source, self.sequences)
        self.assertTrue(state["complete"])

    def test_toshy_personal_layouts_follow_registered_shortcuts(self):
        shortcut_config = setup.STATE / "kglobalshortcutsrc"
        first_line = self.source.decode().splitlines()[0]
        bindings = json.loads(first_line.removeprefix("const bindings = ").removesuffix(";"))
        with shortcut_config.open("w") as config:
            config.write("[kwin]\n")
            for name, chord in bindings.items():
                config.write(f"{setup.PREFIX}{name}={chord},none,Layout\n")
            config.write("unrelated=Ctrl+Alt+Z,none,Other\n")
            config.write("shellrc-layout-Unassigned=none,Ctrl+Alt+A,Disabled\n")

        maps = {}
        def register(name, mappings, when):
            maps[name] = mappings, when

        toshy = dict(DESKTOP_ENV="kde", C=str, keymap=register,
                     cnfg=SimpleNamespace(screen_has_focus=True),
                     ctx_ovl_macos_globals=True, ctx_app_is_remote=False, ctx_app_is_terminal=False,
                     ctx_kbd_is_windows=True, ctx_kbd_is_apple=False, ctx_ovl_terminal_ergo=True,
                     matchProps=lambda **kwargs: lambda ctx: ctx == "konsole")
        dbus = Mock()
        include = ROOT / "desktop/plasma6/toshy-layouts.py"
        with patch.dict(os.environ, XDG_CONFIG_HOME=str(setup.STATE)), patch.dict(sys.modules, dbus=dbus):
            exec(compile(include.read_bytes(), str(include), "exec"), toshy)
        gui, gui_enabled = maps["Vorssaint window layouts (GUI)"]
        terminal, terminal_enabled = maps["Vorssaint window layouts (terminals)"]
        self.assertEqual(len(gui), len(bindings))
        self.assertEqual(len(terminal), len(bindings))
        self.assertTrue(gui_enabled(None))
        self.assertFalse(terminal_enabled(None))
        toshy["ctx_app_is_terminal"] = True
        self.assertTrue(terminal_enabled(None))
        self.assertFalse(gui_enabled(None))
        toshy["ctx_app_is_remote"] = True
        self.assertFalse(terminal_enabled(None))
        self.assertFalse(maps["KRunner from the PC logo key"][1](None))
        toshy["ctx_app_is_remote"] = False
        self.assertTrue(maps["KRunner from the PC logo key"][1](None))
        self.assertEqual(maps["KRunner from the PC logo key"][0], {"LAlt-Space": "Alt-Space"})
        for chord, action in ((gui["LSuper-Alt-T"], "CenterHalf"),
                              (gui["LSuper-Alt-Key_4"], "RightQuarter"),
                              (terminal["LC-Alt-RC-Left"], "PreviousDisplay"),
                              (terminal["LC-Alt-Shift-Enter"], "MarginMaximize")):
            chord()
            dbus.SessionBus.return_value.call_blocking.assert_called_with(
                "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component",
                "invokeShortcut", "s", (setup.PREFIX + action,), timeout=1.0)
        tabs, tabs_enabled = maps["User Konsole numbered tabs"]
        self.assertEqual(tabs, {f"RC-{i}": f"Alt-{i}" for i in range(1, 10)})
        self.assertTrue(tabs_enabled("konsole"))
        self.assertFalse(tabs_enabled("other-app"))

    def test_toshy_device_override_preserves_existing_choices(self):
        source = (ROOT / "desktop/plasma6/toshy-keyboards.py").read_text()
        devices = {"Other board": "Windows"}
        exec(source, {"keyboards_UserCustom_dct": devices})
        self.assertEqual(devices, {"Other board": "Windows", "Keychron  Keychron Link  Keyboard": "Apple"})
        devices = {"KEYCHRON  KEYCHRON LINK  KEYBOARD": "Windows"}
        exec(source, {"keyboards_UserCustom_dct": devices})
        self.assertEqual(devices, {"KEYCHRON  KEYCHRON LINK  KEYBOARD": "Windows"})


if __name__ == "__main__":
    if "--geometry" in sys.argv:
        subprocess.run(["node", str(ROOT / "tests/plasma-layout.js")], input=setup.profile()[0], check=True)
    else:
        unittest.main()
