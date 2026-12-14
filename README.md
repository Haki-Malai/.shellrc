# Shell RC (bash + zsh)

Modular shell config that runs on **macOS zsh** and **Linux bash**. Secrets are kept local (`env/env.sh`) and blocked by Git hooks.

## Contents
- `shell/rc/init.sh` — one loader for both shells
- `shell/rc/*.sh` — numbered modules (aliases, prompt, tools, OS overrides)
- `env/env.example.sh` — template you commit
- `env/env.sh` — your local secrets (ignored)
- `hooks/` — pre-commit / pre-push secret guards
- `shared/.vimrc` — reusable Vim settings, with bundled Gruvbox under `shared/.vim/`

## 0) Prereqs
- macOS: zsh (default), `pbcopy`
- Linux: bash, and one of `wl-copy` or `xclip` or `xsel`
- Optional: `gitleaks` for stronger secret scanning
- Common: `git`

## 1) Clone
```bash
git clone https://github.com/Haki-Malai/.shellrc.git
cd ~/.shellrc
```

2) Wire the shell
macOS (zsh)

Append to ~/.zshrc:

# Shell RC
[ -f "$HOME/.shellrc/shell/rc/init.sh" ] && source "$HOME/.shellrc/shell/rc/init.sh"

Linux (bash)

Append to ~/.bashrc:

# Shell RC
[ -f "$HOME/.shellrc/shell/rc/init.sh" ] && . "$HOME/.shellrc/shell/rc/init.sh"

    If macOS doesn't read ~/.zshrc for login shells, also ensure ~/.zprofile sources it:

grep -q 'source ~/.zshrc' ~/.zprofile 2>/dev/null || echo 'source ~/.zshrc' >> ~/.zprofile

3) Secrets file

cp -n env/env.example.sh env/env.sh
# edit env/env.sh with local values

4) Enable Git hooks

git config core.hooksPath hooks
chmod +x hooks/pre-commit hooks/pre-push

5) Verify

Open a new terminal, then check:

echo "$DOTS_OS"          # mac or linux
type clip                # should resolve to pbcopy/wl-copy/xclip/xsel/clip.exe
lscatclip -h             # helper usage
gdc                      # copies staged diff to clipboard (if in a repo)

## Vim configuration

Interactive shell startup copies `shared/.vimrc` to `~/.vimrc` and the bundled
Gruvbox files to `~/.vim/`. To install or refresh them immediately from the
repository root:

```bash
shell/shared-sync.sh
```

The repository is the source of truth: customize `shared/.vimrc`, then sync it.
Later shell startups replace changes to the managed home copies, while unrelated
files under `~/.vim/` are preserved. Gruvbox is bundled at a fixed upstream revision
and requires no plugin manager or downloads during startup. Attribution, revision,
and license information are in `shared/.vim/gruvbox-source.txt`.

The defaults provide absolute line numbers, a highlighted current line, five lines
of scrolling context, syntax highlighting, and file-type-aware indentation with
four spaces as the fallback. Searches highlight matches as you type and ignore
case unless the query includes a capital letter. Backspace works across indentation
and line breaks; command completion shows a menu. Vim also shows editing mode,
partial commands, and cursor position. Mouse capture and saved undo history are off.

Gruvbox uses a dark background with medium contrast. True color is enabled when
Vim supports it and `COLORTERM` is `truecolor` or `24bit`; otherwise Vim retains
terminal color detection (Gruvbox supports 256 colors). If the theme file is absent,
Vim still opens with its default colors.

Quick reference (press `Esc` to return to normal mode first):

| Keys | Action |
| --- | --- |
| `i` | Start inserting text; `Esc` returns to normal mode |
| `/text` then Enter | Search forward; `n` / `N` move to the next / previous match |
| `Ctrl-L` | Clear search highlighting and redraw the screen |
| `:42` then Enter | Go to line 42 (use `:<number>` for any line) |
| `:number` then Enter | Print the current line with its line number |
| `:w` then Enter | Save |
| `:q` then Enter | Quit; Vim warns if changes have not been saved |
| `:wq` then Enter | Save and quit |

## Choosing Colima storage on macOS

Bash and Zsh use the external SSD at `/Volumes/External` by default. Keep
the `shell/rc/init.sh` source line in your shell startup file and remove
older Colima exports and wrappers. Open a new terminal to pick up the change.

To use the internal SSD for a project and all its subdirectories, run

```bash
cd ~/Workspace/judgmatic
colima-local allow
colima-local start
cd judgmatic-platform
colima-local status
docker ps
```

Approved directories share the `local` VM in `~/.colima`. It starts with
its own images and volumes. Each terminal selects its Docker socket, so
commands such as `pnpm dev:setup` follow the same choice. Leaving the tree
switches back to external storage and leaves both VMs alone.

Use `colima-local list` to see approvals and `colima-local revoke ~/Workspace/judgmatic`
to remove one. The prompt dot and `colima-fix` follow the selected VM.
To recover a specific VM, use `colima-fix --local` or `colima-fix --external`.
Recovery interrupts workloads on that VM.

## Automatic Colima recovery on macOS

With the SSD connected, open a shell outside any local Colima project. Use
an existing default Docker VM on the external volume. For a different mount
point, set `SHELLRC_COLIMA_EXTERNAL_VOLUME` before loading `.shellrc`.
Setup uses the Xcode Command Line Tools and the standard Apple Silicon and
Intel Homebrew paths for Colima, Lima, Docker and jq. Keep this checkout
on the Mac so it remains accessible when the drive disconnects.

```bash
colima-autoheal enable
colima-autoheal status
colima-autoheal check    # Evaluate now
colima-autoheal logs     # View recent recovery attempts
```

Run `enable` once per Mac and again after moving the checkout or changing
the drive. It installs a login LaunchAgent that works with all terminals
closed. Allow **Colima Autoheal** to access removable volumes when macOS
prompts. Check `status` for permission errors, last recovery and live health.
If Docker is already down at setup, start the external profile when ready.
Automatic recovery waits until it sees Docker respond.

After a reconnect, the agent checks Docker and the supported published
services twice before it can call `colima-fix`. A clean stop leaves the VM
off. A failed repair is logged and requires attention. Use `logs` to see
what failed. Run `colima-autoheal disable` to remove the agent and leave
the VM as it is.

## 14 pt text on macOS

Run this from the repository root to set the macOS 26 default reading size and
the text size in every local Apple Terminal and iTerm2 profile. It uses the
Swift command-line tools and runs on demand.

```sh
desktop/macos/font-size.swift
desktop/macos/font-size.swift --check
```

`--check` reads the saved settings and exits successfully when they match.
The macOS reading preference applies to apps that follow the system text size.
Terminal profiles keep their font faces. An already-open session can keep its
previous size until the next normal launch.

## Window tiling on macOS and KDE Plasma 6

The shared Vorssaint profile contains the portable preferences exported from the Mac.
Shell startup installs it at `~/.config/vorssaint/settings.plist`. Vorssaint reads
it on its next launch. To save later changes, run these from the repository root
after changing the settings in the app and before relaunching it. Review the
export for private snippets or local paths before sharing it.

```bash
/Applications/Vorssaint.app/Contents/MacOS/Vorssaint --export-settings shared/.config/vorssaint/settings.plist
git diff -- shared/.config/vorssaint/settings.plist
shell/shared-sync.sh
```

On Plasma 6, open a local terminal that loads this repo. The Linux shell setup
installs the KWin script for the current user, enables native edge snapping and
registers the shortcuts from the same plist. It needs Python 3.9+, systemd's
`busctl`, and KDE's `kreadconfig6` and `kwriteconfig6`. A matching shortcut
takes priority over its previous owner. Other shortcuts for that action survive.
For example, Ctrl+Alt+T now tiles the window into the center half.

| Placement | Mac | Plasma |
| --- | --- | --- |
| Top row of sixths, left to right | ⌃⌥⇧U, ⌃⌥⇧I, ⌃⌥⇧O | Ctrl+Alt+Shift+U, Ctrl+Alt+Shift+I, Ctrl+Alt+Shift+O |
| Bottom row of sixths, left to right | ⌃⌥⇧J, ⌃⌥⇧K, ⌃⌥⇧L | Ctrl+Alt+Shift+J, Ctrl+Alt+Shift+K, Ctrl+Alt+Shift+L |
| Top-center / bottom-center, half width × half height | ⌃⌥I / ⌃⌥K | Ctrl+Alt+I / Ctrl+Alt+K |
| Center half / center two thirds / right quarter | ⌃⌥T / R / 4 | Ctrl+Alt with T / R / 4 |
| Maximize / maximize with margin | ⌃⌥Return / ⌃⌥⇧Return | Ctrl+Alt+Return / Ctrl+Alt+Shift+Return |
| Restore the previous placement | ⌃⌥Delete | Ctrl+Alt+Backspace |
| Previous / next display | ⌃⌥⌘← / → | Ctrl+Alt+Meta with ← / → |

On macOS, Vorssaint’s Command Bar runs the two custom half-width row placements.
Shell startup builds their native Accessibility helper with the Xcode Command Line Tools.
Hold Shift with either shortcut to use the narrower one-third-width tile.

To undo on Plasma, run `python3 desktop/plasma6/setup.py undo` from the repo.
This disables the script, restores displaced shortcuts where the original action
and chord are still available, and pauses automatic setup. Resume with
`python3 desktop/plasma6/setup.py apply`. The recovery record is in
`${XDG_STATE_HOME:-~/.local/state}/shellrc-window-layout/`.

### Personal shortcuts on a fresh Mac-style Arch installation

The [archinstall fork](https://github.com/Haki-Malai/archinstall) provides the
Mac-style desktop and Toshy keyboard setup. To add this account's personal
shortcuts, clone this repository into `~/.shellrc`, load `shell/rc/init.sh`
from your interactive shell, and apply the layout in the signed-in Plasma session.

```bash
python3 ~/.shellrc/desktop/plasma6/setup.py apply
```

In `~/.config/toshy/toshy_config.py`, add this line **inside the `user_apps`
slice**, after existing customizations. Adjust the path if you cloned elsewhere.
It registers the Control+Option placements for GUI apps and terminals, the PC
logo-key + Space alias for KRunner, and Command+1 through Command+9 in Konsole.
If you already have the personal keymaps inline, replace just those definitions
with the include. Keep any unrelated keymaps and overrides.

```python
include(os.path.expanduser("~/.shellrc/desktop/plasma6/toshy-layouts.py"))
```

For the Keychron Link receiver, put this line **inside the `kbtype_override`
slice**, after the `keyboards_UserCustom_dct` definition. Skip it on other devices.

```python
include(os.path.expanduser("~/.shellrc/desktop/plasma6/toshy-keyboards.py"))
```

Run `systemctl --user restart toshy-config.service` after applying the layout
and saving the slices. Toshy reads the registered KWin shortcuts at startup.
Repeat the restart after changing those shortcuts. To disable the overlay,
remove the two include lines you added, restart Toshy, and run the
layout undo command above if you also want to restore the previous KWin bindings.

To opt a Konsole profile into this account's Zsh prompt colors, edit its
**General → Environment** settings and add `SHELLRC_TAHOE_PROMPT=1` alongside
the existing variables. Open a new tab using that profile. Nested Zsh sessions
on the same terminal keep the palette. Remove the variable to disable it in
new tabs.

**Linux desktop check.** With a resizable window focused, try each sixth, center
half, maximize with a margin, then Restore. Drag the title bar to an edge to
check snapping. On two displays, try previous and next display and repeat a side
half toward the neighboring display. Open a second terminal and confirm that
the shortcuts still work. In System Settings → Keyboard → Shortcuts, search for
“Window layout” to inspect the registered actions.

## Tests

Run the cross-shell test suite (bash + zsh):

```bash
./tests/run.sh
```

The harness stubs clipboard and network calls so it can run on both Linux and macOS.
