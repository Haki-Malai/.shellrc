"""Personal Toshy keymaps. Load with include() in the user_apps slice."""

if DESKTOP_ENV == 'kde':
    import configparser
    from functools import partial
    import os

    import dbus

    def invoke_kwin_layout(action):
        try:
            dbus.SessionBus().call_blocking(
                'org.kde.kglobalaccel', '/component/kwin', 'org.kde.kglobalaccel.Component',
                'invokeShortcut', 's', (action,), timeout=1.0,
            )
        except dbus.DBusException as exc:
            error(f'KWin shortcut {action} failed: {exc}')

    def plasma_layout_keymaps():
        shortcuts = configparser.RawConfigParser(strict=False, delimiters=('=',))
        shortcuts.optionxform = str  # KWin action names are case-sensitive.
        config_dir = os.environ.get('XDG_CONFIG_HOME') or os.path.expanduser('~/.config')
        shortcuts.read(os.path.join(config_dir, 'kglobalshortcutsrc'), encoding='utf-8')
        gui, terminal = {}, {}
        if 'kwin' not in shortcuts:
            return gui, terminal
        for action, setting in shortcuts['kwin'].items():
            if not action.startswith('shellrc-layout-'):
                continue
            for chord in setting.split(',', 1)[0].split(r'\t'):
                *modifiers, key = chord.split('+')
                if not {'Ctrl', 'Alt'} <= set(modifiers) <= {'Ctrl', 'Alt', 'Shift', 'Meta'}:
                    continue
                extra = ['Shift'] if 'Shift' in modifiers else []
                if 'Meta' in modifiers:
                    extra.append('RC')  # Toshy's logical Command.
                if key == 'Return':
                    key = 'Enter'
                elif key.isdigit():
                    key = 'Key_' + key
                callback = partial(invoke_kwin_layout, action)
                try:
                    gui[C('-'.join(['LSuper', 'Alt', *extra, key]))] = callback
                    terminal[C('-'.join(['LC', 'Alt', *extra, key]))] = callback
                except KeyError:
                    error(f'Unsupported Toshy key in Plasma window layout: {chord}')
        return gui, terminal

    def local_layouts_enabled():
        return (cnfg.screen_has_focus and ctx_ovl_macos_globals and not ctx_app_is_remote
                and (ctx_kbd_is_windows or ctx_kbd_is_apple))

    try:
        gui_layouts, terminal_layouts = plasma_layout_keymaps()
    except (OSError, configparser.Error) as exc:
        error(f'Could not read Plasma window layout shortcuts: {exc}')
    else:
        keymap('Vorssaint window layouts (GUI)', gui_layouts,
               when=lambda ctx: local_layouts_enabled() and not ctx_app_is_terminal)
        keymap('Vorssaint window layouts (terminals)', terminal_layouts,
               when=lambda ctx: local_layouts_enabled() and ctx_app_is_terminal)

    # Open KRunner from a PC's physical logo key, even inside shortcut-heavy IDEs.
    keymap("KRunner from the PC logo key", {
        C("LAlt-Space"): C("Alt-Space"),
    }, when=lambda ctx: cnfg.screen_has_focus and ctx_kbd_is_windows and not ctx_app_is_remote)

    # Konsole accepts Alt+1 through Alt+9 for numbered tabs.
    is_konsole = matchProps(clas=r'^konsole$|^org\.kde\.Konsole$')
    keymap('User Konsole numbered tabs', {
        C(f'RC-{tab}'): C(f'Alt-{tab}') for tab in range(1, 10)
    }, when=lambda ctx: cnfg.screen_has_focus and ctx_ovl_terminal_ergo and is_konsole(ctx))
