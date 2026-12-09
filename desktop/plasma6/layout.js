// The installer prepends the active shortcuts and margin from the portable plist.
const regions = {
    Left: [0, 0, 1/2, 1], Right: [1/2, 0, 1, 1],
    Top: [0, 0, 1, 1/2], Bottom: [0, 1/2, 1, 1],
    TopLeft: [0, 0, 1/2, 1/2], TopRight: [1/2, 0, 1, 1/2],
    BottomLeft: [0, 1/2, 1/2, 1], BottomRight: [1/2, 1/2, 1, 1],
    LeftThird: [0, 0, 1/3, 1], CenterThird: [1/3, 0, 2/3, 1], RightThird: [2/3, 0, 1, 1],
    LeftTwoThirds: [0, 0, 2/3, 1], RightTwoThirds: [1/3, 0, 1, 1],
    CenterTwoThirds: [1/6, 0, 5/6, 1], CenterHalf: [1/4, 0, 3/4, 1],
    TopCenterQuarter: [1/4, 0, 3/4, 1/2], BottomCenterQuarter: [1/4, 1/2, 3/4, 1],
    RightQuarter: [3/4, 0, 1, 1],
    TopLeftSixth: [0, 0, 1/3, 1/2], TopCenterSixth: [1/3, 0, 2/3, 1/2],
    TopRightSixth: [2/3, 0, 1, 1/2], BottomLeftSixth: [0, 1/2, 1/3, 1],
    BottomCenterSixth: [1/3, 1/2, 2/3, 1], BottomRightSixth: [2/3, 1/2, 1, 1],
    MarginMaximize: [margin, margin, 1 - margin, 1 - margin]
};
const histories = new Map();

/** Round shared boundaries so adjacent tiles meet exactly on odd-sized screens. */
function regionFrame(area, edges) {
    const [left, top, right, bottom] = edges;
    const x = Math.round(area.width * left);
    const y = Math.round(area.height * top);
    return {x: area.x + x, y: area.y + y,
            width: Math.round(area.width * right) - x, height: Math.round(area.height * bottom) - y};
}

const opposites = {Left: "Right", Right: "Left", Top: "Bottom", Bottom: "Top"};

/** Find the nearest output in the requested direction; prefer alignment when tied. */
function neighbor(current, direction) {
    const horizontal = direction === "Left" || direction === "Right";
    const axis = horizontal ? "x" : "y";
    const cross = horizontal ? "y" : "x";
    const crossSize = horizontal ? "height" : "width";
    const sign = direction === "Left" || direction === "Top" ? -1 : 1;
    const origin = current.geometry;
    const candidates = workspace.screens.map(screen => {
        const rect = screen.geometry;
        return {screen, distance: sign * (rect[axis] - origin[axis]),
                offset: Math.abs(rect[cross] + rect[crossSize] / 2 - origin[cross] - origin[crossSize] / 2)};
    }).filter(candidate => candidate.distance > 0);
    candidates.sort((a, b) => a.distance - b.distance || a.offset - b.offset);
    return candidates.length ? candidates[0].screen : null;
}

/** Apply a shortcut to the active window and keep its last placements for Restore. */
function arrange(action) {
    const win = workspace.activeWindow;
    if (!win || win.specialWindow || win.fullScreen || !win.moveable) return;
    const frame = win.frameGeometry;
    const history = histories.get(win) || [];
    const area = workspace.clientArea(KWin.MaximizeArea, win);
    let next;
    if (action === "Restore") {
        next = history.pop();
        if (!next) return;
    } else {
        const previous = {x: frame.x, y: frame.y, width: frame.width, height: frame.height};
        if (action === "PreviousDisplay" || action === "NextDisplay") {
            if (workspace.screens.length < 2) return;
            if (action === "PreviousDisplay") workspace.slotWindowToPrevScreen();
            else workspace.slotWindowToNextScreen();
        } else if (action === "Maximize") {
            if (!win.maximizable) return;
            win.setMaximize(true, true);
        } else if (action === "Center") {
            const width = Math.min(area.width, frame.width);
            const height = Math.min(area.height, frame.height);
            next = {x: area.x + Math.round((area.width - width) / 2),
                    y: area.y + Math.round((area.height - height) / 2), width, height};
        } else {
            if (!win.resizeable || !regions[action]) return;
            next = regionFrame(area, regions[action]);
            if (opposites[action] && history.lastAction === action &&
                Object.keys(next).every(key => Math.abs(next[key] - frame[key]) < 2)) {
                const screen = neighbor(win.output, action);
                if (screen) {
                    const target = workspace.clientArea(KWin.MaximizeArea, screen, workspace.currentDesktop);
                    next = regionFrame(target, regions[opposites[action]]);
                } else if (action === "Top") {
                    next = area;
                }
            }
        }
        if (next && Object.keys(previous).every(key => previous[key] === next[key])) return;
        history.push(previous);
        if (history.length > 30) history.shift();
        histories.set(win, history);
    }
    history.lastAction = action;
    if (next) {
        win.setMaximize(false, false);
        if (win.tile) win.tile = null;
        win.frameGeometry = next;
    }
}

workspace.windowRemoved.connect(win => histories.delete(win));
for (const [action, chord] of Object.entries(bindings)) {
    if (!regions[action] && !["Maximize", "Center", "PreviousDisplay", "NextDisplay", "Restore"].includes(action)) {
        throw new Error("Unsupported shellrc placement: " + action);
    }
    const label = action.replace(/([a-z])([A-Z])/g, "$1 $2");
    registerShortcut("shellrc-layout-" + action, "Window layout: " + label, chord, () => arrange(action));
}
