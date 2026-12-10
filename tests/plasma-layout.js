// Run the installed JavaScript against KWin-shaped output and window fixtures.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const code = fs.readFileSync(0, "utf8");
const first = {geometry: {x: 0, y: 30, width: 1201, height: 900}};
const left = {geometry: {x: -960, y: -70, width: 960, height: 840}};
const start = {x: 90, y: 100, width: 380, height: 450};
const win = {frameGeometry: start, output: first, moveable: true, resizeable: true,
    maximizable: true, setMaximize(v, h) { this.maximized = v && h; }};
const actions = {};
const ws = {screens: [first], activeWindow: win, windowRemoved: {connect() {}},
    clientArea(_, target) { return (target.output || target).geometry; },
    slotWindowToNextScreen() { win.output = left; },
    slotWindowToPrevScreen() { win.output = first; }};
vm.runInNewContext(code, {workspace: ws, KWin: {MaximizeArea: 1},
    registerShortcut(id, label, chord, callback) {
        assert.ok(!actions[chord], chord);
        actions[chord] = callback;
    }});
/** Compare the active frame, including coordinates in negative-origin displays. */
function checkFrame(x, y, width, height) {
    assert.deepEqual({...win.frameGeometry}, {x, y, width, height});
}
assert.equal(Object.keys(actions).length, 29);
for (const [row, chords] of [["Ctrl+Alt+Shift+U","Ctrl+Alt+Shift+I","Ctrl+Alt+Shift+O"],
                             ["Ctrl+Alt+Shift+J","Ctrl+Alt+Shift+K","Ctrl+Alt+Shift+L"]].entries()) {
    for (const [col, chord] of chords.entries()) {
        actions[chord]();
        const x = Math.round(col * 1201 / 3);
        checkFrame(x, 30 + row * 450, Math.round((col + 1) * 1201 / 3) - x, 450);
    }
}
for (let i = 0; i < 6; i++) actions["Ctrl+Alt+Backspace"]();
assert.deepEqual({...win.frameGeometry}, start);
for (const [row, keys] of [["U", "I", "O"], ["J", "K", "L"]].entries()) {
    for (const [col, key] of keys.entries()) {
        actions["Ctrl+Alt+" + key]();
        const x = Math.round(col * 1201 / 4);
        checkFrame(x, 30 + row * 450, Math.round((col + 2) * 1201 / 4) - x, 450);
    }
}
actions["Ctrl+Alt+T"]();
checkFrame(300, 30, 601, 900);
actions["Ctrl+Alt+Shift+Return"]();
checkFrame(60, 75, 1081, 810);
actions["Ctrl+Alt+Return"]();
assert.equal(win.maximized, true);
ws.screens.push(left);
actions["Ctrl+Alt+Left"]();
actions["Ctrl+Alt+Left"]();
checkFrame(-480, -70, 480, 840);
actions["Ctrl+Alt+Meta+Right"]();
actions["Ctrl+Alt+4"]();
checkFrame(-240, -70, 240, 840);
actions["Ctrl+Alt+Meta+Left"]();
assert.equal(win.output, first);
