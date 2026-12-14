#!/usr/bin/env bash

# shellcheck disable=SC2034 # used in zsh context

tests_suite_main() {
  if [ -n "${BASH_VERSION-}" ]; then
    set -euo pipefail
  elif [ -n "${ZSH_VERSION-}" ]; then
    emulate -L sh
    set -eu
    setopt pipefail 2>/dev/null || true
  else
    set -eu
  fi

  local repo_root="${DOTS_REPO_ROOT:-}"
  local clip_file="${SHELLRC_TEST_CLIP_OUTPUT:-}"

  if [ -z "$repo_root" ] || [ -z "$clip_file" ]; then
    echo "missing DOTS_REPO_ROOT or SHELLRC_TEST_CLIP_OUTPUT" >&2
    return 1
  fi

  # shellcheck source=/dev/null
  . "$repo_root/shell/rc/init.sh"

  tests__run=0
  tests__fail=0
  tests__shell="${BASH_VERSION:+bash}${ZSH_VERSION:+zsh}"

  run_test "env loads core modules" test_env_loads
  run_test "Vim shared files install and sync idempotently" test_vim_shared_sync
  run_test "Vorssaint profile sync and Plasma session detection" test_layout_sync
  run_test "Plasma warm startup rechecks changed layout files" test_plasma_startup_cache
  if [ "$DOTS_OS" = mac ]; then
    run_test "Mac terminal profiles retain their faces at 14 pt" test_macos_font_size
  fi
  if [ "$DOTS_OS" = mac ] && [ -d /Applications/Vorssaint.app ]; then
    run_test "Mac centered row helpers install once" test_center_row_install
  fi
  run_test "Plasma shortcut installation, conflict recovery and undo" python3 -B "$DOTS_ROOT/tests/plasma-setup.py"
  if command -v node >/dev/null 2>&1; then
    run_test "KWin placement on single and offset displays" python3 -B "$DOTS_ROOT/tests/plasma-setup.py" --geometry
  else
    printf '  skip KWin geometry fixtures (node not installed)\n'
  fi
  if command -v vim >/dev/null 2>&1; then
    run_test "Vim defaults and Gruvbox load across color modes" test_vim_configuration
  else
    printf '  skip Vim configuration checks (vim not installed)\n'
  fi
  run_test "cd tracks previous directory" test_cd_tracks_previous_directory
  run_test "user switch moves out of foreign home" test_user_switch_moves_out_of_foreign_home
  run_test "pyenv skips foreign unwritable root" test_pyenv_skips_foreign_unwritable_root
  run_test "aliases register" test_aliases_exist
  run_test "autoupdate starts on each init" test_autoupdate_runs_per_init
  run_test "nvm selects newest installed version without eager load" test_nvm_selects_newest_installed_without_eager_load
  run_test "gh workflow run watches dispatched run" test_gh_workflow_run_watch
  run_test "git wrapper defaults" test_git_wrapper_defaults
  run_test "git branch lists all branches with PRs and cleans merged branches" test_git_branch_pr_and_clean
  run_test "git checkout tracks previous branch" test_git_checkout_previous_branch
  run_test "git ri updates base before interactive rebase" test_git_ri_updates_base_before_rebase
  run_test "git commit prints account" test_git_commit_account
  run_test "git lc counts staged or uncommitted lines" test_git_lc
  run_test "git yolo amends and pushes only with force" test_git_yolo
  run_test "git force push uses lease" test_git_push_force_uses_lease
  run_test "git stash includes untracked" test_git_stash_includes_untracked
  run_test "git cdx applies codex worktree patch for current project" test_git_cdx_apply
  run_test "git cdx lists only dirty related worktrees" test_git_cdx_list
  run_test "clip writes via backend" test_clip_backend
  run_test "lsclip emits tree" test_lsclip_tree
  run_test "lsclip max depth" test_lsclip_max_depth
  run_test "lsclip dir arg" test_lsclip_dir_arg
  run_test "lsclip rejects non-git" test_lsclip_non_git
  run_test "lscatclip git mode" test_lscatclip_git
  run_test "lscatclip diff mode" test_lscatclip_diff
  run_test "lscatclip diff on main branch" test_lscatclip_diff_main_branch
  run_test "lscatclip tree output" test_lscatclip_tree
  run_test "lscatclip max depth" test_lscatclip_max_depth
  run_test "lscatclip dir arg" test_lscatclip_dir_arg
  run_test "lscatclip --out excludes" test_lscatclip_out
  run_test "lscatclip --out dir glob excludes subtree" test_lscatclip_out_dir_glob
  run_test "lscatclip --includes content filter" test_lscatclip_includes
  run_test "lscatclip dry output skips clipboard" test_lscatclip_dry
  run_test "lscatclip no matches" test_lscatclip_no_matches
  run_test "lstype ranks lines" test_lstype_lines
  run_test "lstype ranks bytes" test_lstype_bytes
  run_test "lstype dir arg" test_lstype_dir_arg
  run_test "Colima approvals follow physical directories and isolate shells" test_colima_directories
  run_test "Colima mount guard, profile health and targeted recovery" test_colima_storage
  if [ "$DOTS_OS" = mac ]; then
    run_test "Colima autoheal launch agent and guarded reconnect recovery" test_colima_autoheal
  fi
  run_test "colima-fix recovery and failure handling" test_colima_fix_recovery
  run_test "colima-fix rejects unavailable storage and dependencies" test_colima_fix_preconditions
  run_test "Colima SSH cleanup and service response checks" test_colima_health_protocols
  run_test "Colima synchronous check bypasses missing cache and running workers" test_colima_prompt_sync_races
  run_test "Colima startup and prompts do not wait for a slow health check" test_colima_prompt_initial_check
  run_test "Colima prompt health states and placement" test_colima_prompt_states
  run_test "Colima prompt cache and background worker" test_colima_prompt_cache
  run_test "Colima worker is detached without disowning other jobs" test_colima_worker_detached
  run_test "Colima prompt preserves hooks and exit status" test_colima_prompt_hooks
  run_test "prompt includes cat" test_prompt_contains_cat
  run_test "MacTahoe prompt colors require an opted-in Konsole terminal" test_konsole_prompt_palette
  run_test "Zsh fits prompt segments without repeating version probes" test_zsh_prompt_fits_versions
  run_test "prompt colors derive from username hash" test_prompt_username_hash_colors

  printf '%s: %d run, %d failed\n' "${tests__shell:-unknown}" "$tests__run" "$tests__fail"
  if [ "$tests__fail" -eq 0 ]; then
    return 0
  fi
  return 1
}

run_test() {
  tests__run=$(( tests__run + 1 ))
  local name="$1"; shift
  if "$@"; then
    printf '  ✔ %s\n' "$name"
  else
    tests__fail=$(( tests__fail + 1 ))
    printf '  ✖ %s\n' "$name"
  fi
}

make_tmp_dir() {
  mktemp -d "${TMPDIR:-/tmp}/shellrc-case.XXXXXX"
}

reset_clip_capture() {
  : > "${SHELLRC_TEST_CLIP_OUTPUT:?}"
}

clip_contents() {
  cat -- "${SHELLRC_TEST_CLIP_OUTPUT:?}"
}

test_macos_font_size() (
  {
    sed '1d' "$DOTS_ROOT/desktop/macos/font-size.swift"
    cat "$DOTS_ROOT/tests/font-size.swift"
  } | /usr/bin/swift -D FONT_SIZE_FIXTURE -
)

test_center_row_install() (
  local dest="$HOME/.local/share/shellrc-window-layout"
  [ -x "$dest/top-center" ] && [ "$dest/top-center" -ef "$dest/bottom-center" ] || return 1
  local original
  original="$(ls -i "$dest/top-center")" || return 1
  sh "$DOTS_ROOT/desktop/macos/install-center-rows.sh" || return 1
  [ "$original" = "$(ls -i "$dest/top-center")" ]
)

test_layout_sync() (
  local rel=".config/vorssaint/settings.plist"
  cmp -s "$DOTS_ROOT/shared/$rel" "$HOME/$rel" || return 1
  touch -t 200001010000 "$HOME/$rel" || return 1
  "$DOTS_ROOT/shell/shared-sync.sh" --quiet || return 1
  [ "$HOME/$rel" -ot "$DOTS_ROOT/shared/$rel" ] || return 1
  XDG_CURRENT_DESKTOP=GNOME KDE_SESSION_VERSION=6 python3 "$DOTS_ROOT/desktop/plasma6/setup.py" auto || return 1
  [ ! -e "$HOME/.local/state/shellrc-window-layout" ] || return 1
  local called=0
  python3() {
    [ "$1" = "$DOTS_ROOT/desktop/plasma6/setup.py" ] && [ "$2" = auto ] || return 1
    called=$((called + 1))
  }
  export KDE_SESSION_VERSION=6 XDG_CURRENT_DESKTOP=GNOME SSH_CONNECTION=""
  . "$DOTS_ROOT/shell/rc/90-os-linux.sh"
  [ "$called" = 0 ] || return 1
  XDG_CURRENT_DESKTOP=KDE
  . "$DOTS_ROOT/shell/rc/90-os-linux.sh"
  [ "$called" = 1 ] || return 1
  SSH_CONNECTION=test
  . "$DOTS_ROOT/shell/rc/90-os-linux.sh"
  [ "$called" = 1 ]
)

test_plasma_startup_cache() (
  command -v sha256sum >/dev/null 2>&1 || return 0
  local tmp module state pkg called=0 fail=0
  tmp=$(make_tmp_dir) || return 1
  trap 'rm -rf "$tmp"' EXIT
  module="$DOTS_ROOT/shell/rc/90-os-linux.sh"
  export DOTS_ROOT="$tmp/repo" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data"
  export XDG_CURRENT_DESKTOP=KDE KDE_SESSION_VERSION=6 SSH_CONNECTION=""
  state="$XDG_STATE_HOME/shellrc-window-layout"
  pkg="$XDG_DATA_HOME/kwin/scripts/shellrc-window-layout"
  mkdir -p "$DOTS_ROOT/desktop/plasma6" "$DOTS_ROOT/shared/.config/vorssaint" "$state" "$pkg/contents/code" || return 1
  touch "$DOTS_ROOT/desktop/plasma6/setup.py" "$DOTS_ROOT/desktop/plasma6/layout.js" "$DOTS_ROOT/desktop/plasma6/metadata.json" \
    "$DOTS_ROOT/shared/.config/vorssaint/settings.plist" "$state/state.json" "$pkg/metadata.json" || return 1
  printf 'a' > "$pkg/contents/code/main.js"
  python3() { called=$((called + 1)); return "$fail"; }
  . "$module"
  . "$module"
  [ "$called" = 1 ] || return 1
  touch -r "$pkg/contents/code/main.js" "$tmp/mtime"
  printf 'b' > "$pkg/contents/code/main.js"
  touch -r "$tmp/mtime" "$pkg/contents/code/main.js"
  fail=1
  . "$module"
  . "$module"
  [ "$called" = 3 ] || return 1
  fail=0
  . "$module"
  . "$module"
  [ "$called" = 4 ] || return 1
  printf 'new profile' > "$DOTS_ROOT/shared/.config/vorssaint/settings.plist"
  . "$module"
  [ "$called" = 5 ] || return 1
  rm "$pkg/contents/code/main.js"
  . "$module"
  . "$module"
  [ "$called" = 7 ]
)

test_konsole_prompt_palette() (
  local module="$DOTS_ROOT/shell/rc/50-prompt.sh"
  if [ -n "${BASH_VERSION-}" ]; then
    KONSOLE_VERSION=1 SHELLRC_TAHOE_PROMPT=1 . "$module"
    ! type _mactahoe_konsole_prompt_ink >/dev/null 2>&1
    return
  fi

  local test_case marker konsole expected
  for test_case in marked same_tty another_tty no_konsole unmarked; do
    konsole=1 expected=10
    case "$test_case" in
      marked) marker=1 ;;
      same_tty) marker=/dev/pts/1 ;;
      another_tty) marker=/dev/pts/2; expected=70 ;;
      no_konsole) marker=1; konsole=""; expected=70 ;;
      unmarked) marker=""; expected=70 ;;
    esac
    KONSOLE_VERSION="$konsole" SHELLRC_TAHOE_PROMPT="$marker" zsh -fc '
      TTY=/dev/pts/1
      . "$1"
      trap _shellrc_colima_cleanup EXIT
      PROMPT="%F{70}%~%f"
      for hook in $precmd_functions; do "$hook"; done
      [[ $PROMPT == "%F{${2}}%~%f" ]] || exit 1
      [[ $2 != 10 || $SHELLRC_TAHOE_PROMPT == $TTY ]]
    ' zsh "$module" "$expected" || return 1
  done
)

test_env_loads() {
  [ -n "${DOTS_ROOT-}" ] || return 1
  [ -d "$DOTS_ROOT" ] || return 1
  [ "$DOTS_ROOT" = "$DOTS_REPO_ROOT" ] || return 1
  [ -n "${DOTS_OS-}" ] || return 1
  type lsclip >/dev/null 2>&1 || return 1
  type lscatclip >/dev/null 2>&1 || return 1
  type clip >/dev/null 2>&1 || return 1
}

# /**
#  * Verify startup installation, unchanged-file skipping, and managed updates.
#  * @returns {number} Zero when shared Vim files sync without disturbing other files.
#  */
test_vim_shared_sync() (
  local tmp rel
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  for rel in .vimrc .vim/colors/gruvbox.vim .vim/autoload/gruvbox.vim .vim/gruvbox-source.txt; do
    cmp -s "$DOTS_ROOT/shared/$rel" "$HOME/$rel" || return 1
  done

  env HOME="$tmp" "$DOTS_ROOT/shell/shared-sync.sh" --quiet || return 1
  printf 'keep me\n' >"$tmp/.vim/unmanaged.vim"
  touch -t 200001010000 "$tmp/.vimrc" || return 1
  env HOME="$tmp" "$DOTS_ROOT/shell/shared-sync.sh" 2>"$tmp/sync-output" || return 1
  [ ! -s "$tmp/sync-output" ] || return 1
  [ "$tmp/.vimrc" -ot "$DOTS_ROOT/shared/.vimrc" ] || return 1

  printf 'changed locally\n' >"$tmp/.vimrc"
  env HOME="$tmp" "$DOTS_ROOT/shell/shared-sync.sh" --quiet || return 1
  cmp -s "$DOTS_ROOT/shared/.vimrc" "$tmp/.vimrc" || return 1
  [ "$(cat "$tmp/.vim/unmanaged.vim")" = 'keep me' ] || return 1
)

# /**
#  * Load the installed vimrc and check editing behavior and theme fallbacks.
#  * @returns {number} Zero when Vim starts correctly in every tested color mode.
#  */
test_vim_configuration() (
  local tmp color
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  env HOME="$tmp" "$DOTS_ROOT/shell/shared-sync.sh" --quiet || return 1
  cat >"$tmp/check.vim" <<'EOF'
call assert_equal(expand('~/.vimrc'), $MYVIMRC)
call assert_equal(1, &number)
call assert_equal(0, &relativenumber)
call assert_equal(1, &cursorline)
call assert_equal(5, &scrolloff)
call assert_equal([4, 4, 4, 1], [&tabstop, &shiftwidth, &softtabstop, &expandtab])
call assert_equal(1, &autoindent)
call assert_equal([1, 1, 1, 1], [&incsearch, &hlsearch, &ignorecase, &smartcase])
call assert_equal([1, 1, 1], [&ruler, &showcmd, &showmode])
call assert_equal('indent,eol,start', &backspace)
call assert_equal(1, &wildmenu)
call assert_equal('longest:full,full', &wildmode)
call assert_equal('', &mouse)
if has('persistent_undo')
  call assert_equal(0, &undofile)
endif
call assert_true(exists('g:syntax_on'))
call assert_equal(1, get(g:, 'did_load_filetypes', 0))
call assert_equal(1, get(g:, 'did_load_ftplugin', 0))
call assert_equal(1, get(g:, 'did_indent_on', 0))
let mapping = maparg("\<C-l>", 'n', 0, 1)
call assert_equal(':nohlsearch<CR><C-l>', get(mapping, 'rhs', ''))
call assert_equal(1, get(mapping, 'noremap', 0))
call assert_equal('dark', &background)
call assert_equal('medium', g:gruvbox_contrast_dark)
if has('termguicolors')
  call assert_equal($COLORTERM ==# 'truecolor' || $COLORTERM ==# '24bit', &termguicolors)
endif
if $VIM_TEST_THEME ==# 'present'
  call assert_equal('gruvbox', get(g:, 'colors_name', ''))
  call assert_equal('235', synIDattr(hlID('Normal'), 'bg', 'cterm'))
  call assert_true(exists('*GruvboxHlsShowCursor'))
  call gruvbox#hls_show()
  call assert_equal(1, &hlsearch)
else
  call assert_notequal('gruvbox', get(g:, 'colors_name', ''))
endif
if !empty(v:errors)
  call writefile(v:errors, $VIM_TEST_ERRORS)
  cquit
endif
qa!
EOF
  for color in '' truecolor 24bit; do
    if ! env -i HOME="$tmp" PATH="$PATH" TERM=xterm-256color COLORTERM="$color" \
      VIM_TEST_THEME=present VIM_TEST_ERRORS="$tmp/errors" \
      vim -N -n -i NONE -T xterm-256color -S "$tmp/check.vim" >"$tmp/output" 2>&1; then
      cat "$tmp/errors" "$tmp/output" 2>/dev/null
      return 1
    fi
  done
  rm "$tmp/.vim/colors/gruvbox.vim"
  if ! env -i HOME="$tmp" PATH="$PATH" TERM=xterm-256color COLORTERM='' \
    VIM_TEST_THEME=absent VIM_TEST_ERRORS="$tmp/errors" \
    vim -N -n -i NONE -T xterm-256color -S "$tmp/check.vim" >"$tmp/output" 2>&1; then
    cat "$tmp/errors" "$tmp/output" 2>/dev/null
    return 1
  fi
)

test_cd_tracks_previous_directory() {
  local base first second initial
  base="$(make_tmp_dir)" || return 1
  first="$base/first"
  second="$base/second"
  mkdir -p "$first" "$second" || { rm -rf "$base"; return 1; }

  (
    initial="$PWD"
    unset lastDir
    cd "$first" || return 1
    [ "$lastDir" = "$initial" ] || return 1
    cd "$second" || return 1
    [ "$lastDir" = "$first" ] || return 1
    cd "$base/missing" >/dev/null 2>&1 && return 1
    [ "$PWD" = "$second" ] || return 1
    [ "$lastDir" = "$first" ] || return 1
  ) || { rm -rf "$base"; return 1; }

  rm -rf "$base"
}

test_user_switch_moves_out_of_foreign_home() {
  local tmp users_root current_user current_home foreign_dir result
  tmp="$(make_tmp_dir)" || return 1
  users_root="$tmp/users"
  current_user="$(id -un 2>/dev/null)" || { rm -rf "$tmp"; return 1; }
  current_home="$users_root/$current_user"
  foreign_dir="$users_root/previous-user/project"

  mkdir -p "$current_home" "$foreign_dir" || { rm -rf "$tmp"; return 1; }
  result="$(
    cd "$foreign_dir" || exit 1
    SHELLRC_TEST_USERS_ROOT="$users_root"
    HOME="$current_home"
    export SHELLRC_TEST_USERS_ROOT HOME
    . "$DOTS_REPO_ROOT/shell/rc/01-user-context.sh"
    printf '%s\n' "$PWD"
  )" || { rm -rf "$tmp"; return 1; }

  [ "$result" = "$current_home" ] || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
}

test_pyenv_skips_foreign_unwritable_root() {
  local tmp users_root foreign_pyenv fakebin marker
  tmp="$(make_tmp_dir)" || return 1
  users_root="$tmp/users"
  foreign_pyenv="$users_root/previous-user/.pyenv"
  fakebin="$tmp/bin"
  marker="$tmp/pyenv-called"

  mkdir -p "$foreign_pyenv/shims" "$fakebin" || { rm -rf "$tmp"; return 1; }
  chmod 0555 "$foreign_pyenv" "$foreign_pyenv/shims" || { rm -rf "$tmp"; return 1; }
  printf '%s\n' '#!/bin/sh' 'printf called > "$SHELLRC_TEST_PYENV_MARKER"' 'exit 0' > "$fakebin/pyenv"
  chmod +x "$fakebin/pyenv" || { chmod 0755 "$foreign_pyenv" "$foreign_pyenv/shims"; rm -rf "$tmp"; return 1; }

  (
    export SHELLRC_TEST_USERS_ROOT="$users_root"
    export SHELLRC_TEST_PYENV_MARKER="$marker"
    export PYENV_ROOT="$foreign_pyenv"
    export PATH="$fakebin:$PATH"
    . "$DOTS_REPO_ROOT/shell/rc/01-user-context.sh"
    . "$DOTS_REPO_ROOT/shell/rc/05-pyenv.sh"
  ) || { chmod 0755 "$foreign_pyenv" "$foreign_pyenv/shims"; rm -rf "$tmp"; return 1; }

  chmod 0755 "$foreign_pyenv" "$foreign_pyenv/shims"
  [ ! -f "$marker" ] || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
}

test_aliases_exist() {
  alias ls >/dev/null 2>&1 || return 1
  alias vi >/dev/null 2>&1 || return 1
  alias colima-autoheal | command grep -F -- '"$DOTS_ROOT/shell/colima-autoheal.sh"' >/dev/null || return 1
  alias colima-fix | command grep -F -- '"$DOTS_ROOT/shell/colima-fix.sh"' >/dev/null || return 1
  if [ "${DOTS_OS-}" = "mac" ]; then
    alias nmr >/dev/null 2>&1 || return 1
    alias nmr | command grep -F -- "dscacheutil -flushcache" >/dev/null || return 1
    alias nmr | command grep -F -- "networksetup -setdnsservers Wi-Fi 1.1.1.1 8.8.8.8" >/dev/null || return 1
  fi
  if [ "${DOTS_OS-}" = "linux" ]; then
    alias nmr >/dev/null 2>&1 || return 1
    alias nmr | command grep -F -- "sudo systemctl restart NetworkManager" >/dev/null || return 1
  fi
}

test_autoupdate_runs_per_init() {
  local tmp marker stamp_count fakebin
  tmp="$(make_tmp_dir)" || return 1
  marker="$tmp/fetch.count"
  fakebin="$tmp/bin"
  mkdir -p "$fakebin" "$tmp/repo"
  cat >"$fakebin/git" <<'EOF'
#!/bin/sh
[ "$1" = "--no-pager" ] && shift
case "$1" in
  rev-parse)
    exit 0
    ;;
  status)
    exit 0
    ;;
  fetch)
    count=0
    [ -f "$SHELLRC_TEST_FETCH_COUNT" ] && read -r count < "$SHELLRC_TEST_FETCH_COUNT"
    count=$(( count + 1 ))
    printf '%s\n' "$count" > "$SHELLRC_TEST_FETCH_COUNT"
    exit 0
    ;;
  rev-list)
    printf '0 0\n'
    exit 0
    ;;
esac
exit 1
EOF
  chmod +x "$fakebin/git"
  (
    i=0
    export TMPDIR="$tmp"
    export DOTS_AUTOUPDATE=1
    export DOTS_ROOT="$tmp/repo"
    export PATH="$fakebin:$PATH"
    export SHELLRC_TEST_FETCH_COUNT="$marker"
    . "$DOTS_REPO_ROOT/shell/rc/20-autoupdate.sh"
    while [ "$i" -lt 50 ]; do
      [ "$(cat "$marker" 2>/dev/null || true)" = "1" ] && break
      i=$(( i + 1 ))
      sleep 0.05
    done
    [ "$(cat "$marker" 2>/dev/null || true)" = "1" ] || return 1
    i=0
    . "$DOTS_REPO_ROOT/shell/rc/20-autoupdate.sh"
    while [ "$i" -lt 50 ]; do
      [ "$(cat "$marker" 2>/dev/null || true)" = "2" ] && break
      i=$(( i + 1 ))
      sleep 0.05
    done
  ) || { rm -rf "$tmp"; return 1; }

  [ "$(cat "$marker")" = "2" ] || { rm -rf "$tmp"; return 1; }
  stamp_count="$(find "$tmp" -maxdepth 1 -name '.shellrc-autoupdate.*.ts' -print | wc -l | tr -d ' ')"
  [ "$stamp_count" = "0" ] || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
}

test_nvm_selects_newest_installed_without_eager_load() {
  local tmp log
  tmp="$(make_tmp_dir)" || return 1
  log="$tmp/nvm.log"
  mkdir -p "$tmp/nvm/versions/node/v20.19.5/bin" "$tmp/nvm/versions/node/v25.9.0/bin"
  touch "$tmp/nvm/versions/node/v20.19.5/bin/node" "$tmp/nvm/versions/node/v25.9.0/bin/node"
  chmod +x "$tmp/nvm/versions/node/v20.19.5/bin/node" "$tmp/nvm/versions/node/v25.9.0/bin/node"
  cat >"$tmp/nvm/nvm.sh" <<'EOF'
printf 'source:%s\n' "$*" >> "${SHELLRC_TEST_NVM_LOG:?}"
nvm() {
  printf 'call:%s\n' "$*" >> "${SHELLRC_TEST_NVM_LOG:?}"
}
EOF

  (
    export NVM_DIR="$tmp/nvm"
    export SHELLRC_TEST_NVM_LOG="$log"
    unset -f nvm 2>/dev/null || true
    . "$DOTS_REPO_ROOT/shell/rc/60-devtools.sh"
    [ ! -e "$log" ] || return 1
    case "$PATH" in
      "$tmp/nvm/versions/node/v25.9.0/bin:"*) ;;
      *) return 1 ;;
    esac
    nvm current
  ) || { rm -rf "$tmp"; return 1; }

  command grep -Fx -- "source:--no-use" "$log" >/dev/null || { rm -rf "$tmp"; return 1; }
  command grep -Fx -- "call:current" "$log" >/dev/null || { rm -rf "$tmp"; return 1; }
  ! command grep -F -- "call:use" "$log" >/dev/null || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
}

test_gh_workflow_run_watch() {
  local expected fakebin log output rc tmp
  tmp="$(make_tmp_dir)" || return 1
  fakebin="$tmp/bin"
  log="$tmp/gh.log"
  mkdir -p "$fakebin" || { rm -rf "$tmp"; return 1; }

  cat >"$fakebin/gh" <<'EOF'
#!/bin/sh
printf '%s' "${1-}" >> "${SHELLRC_TEST_GH_LOG:?}"
shift || true
for arg in "$@"; do
  printf '\t%s' "$arg" >> "$SHELLRC_TEST_GH_LOG"
done
printf '\n' >> "$SHELLRC_TEST_GH_LOG"

if [ "${1-}" = "run" ] && [ "${2-}" = "fail.yml" ]; then
  exit 7
fi
if [ "${1-}" = "run" ]; then
  printf '%s\n' 'https://github.com/Judgmatic/WC-pipeline/actions/runs/30172856146'
  exit 0
fi
if [ "${1-}" = "watch" ]; then
  printf 'watching %s\n' "${2-}"
  exit 0
fi
exit 2
EOF
  chmod +x "$fakebin/gh"

  (
    PATH="$fakebin:$PATH"
    SHELLRC_TEST_GH_LOG="$log"
    export PATH SHELLRC_TEST_GH_LOG
    hash -r 2>/dev/null || true

    output="$(gh workflow run run-pipeline.yml --repo Judgmatic/WC-pipeline --ref main -f effort=medium -w)" || return 1
    printf '%s\n' "$output" | command grep -Fx -- 'https://github.com/Judgmatic/WC-pipeline/actions/runs/30172856146' >/dev/null || return 1
    printf '%s\n' "$output" | command grep -Fx -- 'watching 30172856146' >/dev/null || return 1
    expected="$(printf 'workflow\trun\trun-pipeline.yml\t--repo\tJudgmatic/WC-pipeline\t--ref\tmain\t-f\teffort=medium')"
    [ "$(command sed -n '1p' "$log")" = "$expected" ] || return 1
    expected="$(printf 'run\twatch\t30172856146\t--repo\tJudgmatic/WC-pipeline')"
    [ "$(command sed -n '2p' "$log")" = "$expected" ] || return 1

    : > "$log"
    gh workflow run other.yml -f target=review_pr >/dev/null || return 1
    expected="$(printf 'workflow\trun\tother.yml\t-f\ttarget=review_pr')"
    [ "$(command sed -n '1p' "$log")" = "$expected" ] || return 1
    [ "$(command wc -l < "$log" | tr -d ' ')" = "1" ] || return 1

    : > "$log"
    if gh workflow run fail.yml -w >/dev/null 2>&1; then
      return 1
    else
      rc=$?
    fi
    [ "$rc" -eq 7 ] || return 1
    [ "$(command wc -l < "$log" | tr -d ' ')" = "1" ] || return 1
  ) || { rm -rf "$tmp"; return 1; }

  rm -rf "$tmp"
}

test_git_wrapper_defaults() {
  local def
  def="$(typeset -f git 2>/dev/null || true)"
  [ -n "$def" ] || return 1
  printf '%s\n' "$def" | command grep -F -- "command git --no-pager" >/dev/null || return 1
}

test_git_branch_pr_and_clean() {
  local backup_checked_worktree checked_worktree expected fakebin not_repo output remote repo
  repo="$(make_tmp_dir)" || return 1
  remote="$repo/origin.git"
  fakebin="$repo/bin"
  backup_checked_worktree="$repo/backup-checked-worktree"
  checked_worktree="$repo/checked-worktree"
  not_repo="$repo/not-a-repo"
  mkdir -p "$fakebin" "$not_repo" || { rm -rf "$repo"; return 1; }
  cat >"$fakebin/gh" <<'EOF'
#!/bin/sh
if [ "$1" = api ]; then
  printf 'open-pr\t%s\topen\t101\n' "$(git rev-parse open-pr)"
  printf 'closed-pr\t%s\tclosed\t301\n' "$(git rev-parse alias-closed)"
  printf 'moved-pr\t%s\tmerged\t401\n' "$(git rev-parse main)"
  exit 0
fi
state=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "--state" ]; then
    shift
    state="${1-}"
  fi
  shift
done
case "$state" in
  open)
    printf '101\topen-pr\thttps://example.test/pr/101\n'
    printf '999\tnot-local\thttps://example.test/pr/999\n'
    ;;
  merged)
    printf '201\tmerged-gone\thttps://example.test/pr/201\n'
    printf '202\tstill-remote\thttps://example.test/pr/202\n'
    printf '203\tmerged-checked-out\thttps://example.test/pr/203\n'
    ;;
  *)
    exit 2
    ;;
esac
EOF
  chmod +x "$fakebin/gh"
  command git init --bare -q "$remote" || { rm -rf "$repo"; return 1; }

  (
    cd "$repo" || return 1
    mkdir project
    cd project || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    git remote add origin "$remote"
    git push -u origin main -q
    git branch open-pr
    git branch merged-gone
    git branch still-remote
    git branch merged-checked-out
    git branch no-pr
    git branch backup/checked-out
    git branch backup/local-only
    git branch backup/still-remote
    git branch other/keep
    git push origin open-pr merged-gone still-remote merged-checked-out backup/still-remote -q
    command git worktree add -q "$backup_checked_worktree" backup/checked-out
    command git worktree add -q "$checked_worktree" merged-checked-out
    command git --git-dir="$remote" update-ref -d refs/heads/merged-gone
    command git --git-dir="$remote" update-ref -d refs/heads/merged-checked-out
    PATH="$fakebin:$PATH"
    export PATH
    hash -r 2>/dev/null || true

    output="$(git branch --pr)" || return 1
    [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 10 ] || return 1
    expected="$(printf '  \033[35m#101\033[0m \033[1;32mopen-pr\033[0m \033[36mhttps://example.test/pr/101\033[0m')"
    printf '%s\n' "$output" | command grep -Fx -- "$expected" >/dev/null || return 1
    expected="$(printf '* \033[32mmain\033[0m')"
    printf '%s\n' "$output" | command grep -Fx -- "$expected" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -Fx -- "  no-pr" >/dev/null || return 1
    expected="$(printf '+ \033[36mmerged-checked-out\033[0m')"
    printf '%s\n' "$output" | command grep -Fx -- "$expected" >/dev/null || return 1
    ! printf '%s\n' "$output" | command grep -Fq -- "not-local" || return 1
    git branch --list main | command grep -F -- "main" >/dev/null || return 1

    output="$(printf 'n\n' | git branch --clean 2>&1)" || return 1
    printf '%s\n' "$output" | command grep -F -- "#201" | command grep -F -- "merged-gone" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "Skipping checked-out branch: merged-checked-out" >/dev/null || return 1
    ! printf '%s\n' "$output" | command grep -Fq -- "#202" || return 1
    printf '%s\n' "$output" | command grep -F -- "Cancelled." >/dev/null || return 1
    command git show-ref --verify --quiet refs/heads/merged-gone || return 1

    output="$(printf 'yes\n' | git branch --clean 'backup/*' 2>&1)" || return 1
    printf '%s\n' "$output" | command grep -F -- "#201" | command grep -F -- "merged-gone" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "backup/local-only" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "backup/still-remote" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "Skipping checked-out branch: backup/checked-out" >/dev/null || return 1
    ! printf '%s\n' "$output" | command grep -Fq -- "other/keep" || return 1
    printf '%s\n' "$output" | command grep -F -- "Force-delete 3 local branches?" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "Deleted branch merged-gone" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "Deleted branch backup/local-only" >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "Deleted branch backup/still-remote" >/dev/null || return 1
    ! command git show-ref --verify --quiet refs/heads/merged-gone || return 1
    ! command git show-ref --verify --quiet refs/heads/backup/local-only || return 1
    ! command git show-ref --verify --quiet refs/heads/backup/still-remote || return 1
    command git --git-dir="$remote" show-ref --verify --quiet refs/heads/backup/still-remote || return 1
    command git show-ref --verify --quiet refs/heads/still-remote || return 1
    command git show-ref --verify --quiet refs/heads/merged-checked-out || return 1
    command git show-ref --verify --quiet refs/heads/no-pr || return 1
    command git show-ref --verify --quiet refs/heads/backup/checked-out || return 1
    command git show-ref --verify --quiet refs/heads/other/keep || return 1

    command git --git-dir="$remote" symbolic-ref HEAD refs/heads/main
    git switch -qc closed-pr
    git commit --allow-empty -qm "closed PR work"
    git push -qu origin closed-pr
    git branch --track alias-closed origin/closed-pr
    git branch moved-pr
    git branch young
    git switch -q main
    output="$(awk 'BEGIN { for (i=0; i<32; i++) print "n" }' | git branch --clean --stale 30)" || return 1
    printf '%s\n' "$output" | command grep 'alias-closed .*exact head of closed PR #301' >/dev/null || return 1
    printf '%s\n' "$output" | command grep 'no-pr .*reachable from origin/main' >/dev/null || return 1
    ! printf '%s\n' "$output" | command grep -E 'open-pr |merged-checked-out |backup/checked-out |moved-pr |young |main  ' >/dev/null || return 1
    output="$(awk 'BEGIN { for (i=0; i<32; i++) print "n" }' | git branch --clean --stale 0)" || return 1
    printf '%s\n' "$output" | command grep 'moved-pr .*merged PR #401 has a different tip' >/dev/null || return 1
    printf '%s\n' "$output" | command grep 'young .*no matching PR' >/dev/null || return 1
    # A single yes approves only the first displayed ref. EOF preserves the next.
    output="$(printf 'y\n' | git branch --clean --stale 0)" || return 1
    [ "$(printf '%s\n' "$output" | command grep -c 'Deleted branch')" -eq 1 ] || return 1
    command git show-ref --verify --quiet refs/heads/open-pr || return 1
    if git branch --clean --stale invalid >/dev/null 2>&1; then return 1; fi

    cd "$not_repo" || return 1
    if output="$(git branch --pr 2>&1)"; then
      return 1
    fi
    printf '%s\n' "$output" | command grep -F -- "not a git repo" >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_checkout_previous_branch() {
  local repo
  repo="$(make_tmp_dir)" || return 1
  (
    cd "$repo" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    git branch short
    git branch feature
    git branch sixsix
    git branch longfeature
    unset previousBranch
    git checkout short -q || return 1
    [ "${previousBranch-}" = "main" ] || return 1
    git checkout feature -q || return 1
    [ "${previousBranch-}" = "short" ] || return 1
    git checkout main -q || return 1
    [ "${previousBranch-}" = "feature" ] || return 1
    git checkout "$previousBranch" -q || return 1
    [ "$(git symbolic-ref --quiet --short HEAD)" = "feature" ] || return 1
    [ "${previousBranch-}" = "main" ] || return 1
    git checkout does-not-exist >/dev/null 2>&1 && return 1
    [ "${previousBranch-}" = "main" ] || return 1
    git checkout sixsix -q || return 1
    [ "${previousBranch-}" = "feature" ] || return 1
    git checkout longfeature -q || return 1
    [ "${previousBranch-}" = "sixsix" ] || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_ri_updates_base_before_rebase() {
  local repo remote seed work main_head dev_head merge_base
  repo="$(make_tmp_dir)" || return 1
  remote="$repo/origin.git"
  seed="$repo/seed"
  work="$repo/work"
  git init --bare -q "$remote"
  mkdir -p "$seed"
  (
    cd "$seed" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    git remote add origin "$remote"
    git push -u origin main -q
    git clone -q -b main "$remote" "$work"
    printf 'upstream\n' >upstream.txt
    git add upstream.txt
    git commit -m "upstream" -q
    git push origin main -q
    git checkout -b dev -q
    printf 'dev\n' >dev.txt
    git add dev.txt
    git commit -m "dev" -q
    git push origin dev -q
    cd "$work" || return 1
    git config user.email "test@example.com"
    git config user.name "Test User"
    git checkout -b feature -q
    printf 'feature\n' >feature.txt
    git add feature.txt
    git commit -m "feature" -q
    unset previousBranch
    GIT_SEQUENCE_EDITOR=true git ri || return 1
    [ "$(git symbolic-ref --quiet --short HEAD)" = "feature" ] || return 1
    [ "${previousBranch-}" = "main" ] || return 1
    main_head="$(git rev-parse main)" || return 1
    [ "$main_head" = "$(git rev-parse origin/main)" ] || return 1
    merge_base="$(git merge-base feature main)" || return 1
    [ "$merge_base" = "$main_head" ] || return 1
    git checkout -b feature_dev main -q
    printf 'feature dev\n' >feature-dev.txt
    git add feature-dev.txt
    git commit -m "feature dev" -q
    unset previousBranch
    GIT_SEQUENCE_EDITOR=true git ri dev || return 1
    [ "$(git symbolic-ref --quiet --short HEAD)" = "feature_dev" ] || return 1
    [ "${previousBranch-}" = "dev" ] || return 1
    dev_head="$(git rev-parse dev)" || return 1
    [ "$dev_head" = "$(git rev-parse origin/dev)" ] || return 1
    merge_base="$(git merge-base feature_dev dev)" || return 1
    [ "$merge_base" = "$dev_head" ] || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_commit_account() {
  local repo output color
  repo="$(make_tmp_dir)" || return 1
  (
    cd "$repo" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    output="$(git commit -m "base" 2>&1)" || return 1
    color="$(_shellrc_prompt_color_codes)"
    color="${color%% *}"
    printf '%s\n' "$output" | command grep -F -- "Commiter identity: " >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "$(printf '\033[0;1;38;5;%smTest User\033[0m <test@example.com>' "${color:-178}")" >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_lc() {
  local expected repo output remote
  repo="$(make_tmp_dir)" || return 1
  remote="$repo/origin.git"
  git init --bare -q "$remote"
  (
    cd "$repo" || return 1
    mkdir project
    cd project || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'one\ntwo\nthree\n' >base.txt
    printf 'other\n' >other.txt
    git add base.txt other.txt
    git commit -m "base" -q
    git branch -M main
    git remote add origin "$remote"
    git push -u origin main -q
    output="$(git lc)" || return 1
    expected="$(printf '\033[32m+0\033[0m \033[31m-0\033[0m')"
    [ "$output" = "$expected" ] || return 1
    output="$(git lc -v)" || return 1
    expected="$(printf 'current\n\033[32m+0\033[0m \033[31m-0\033[0m total\n\nbranch (origin/main)\n\033[32m+0\033[0m \033[31m-0\033[0m total\n\nbranch + current\n\033[32m+0\033[0m \033[31m-0\033[0m total')"
    [ "$output" = "$expected" ] || return 1
    git checkout -b feature -q
    printf 'branch one\nbranch two\n' >branch.txt
    git add branch.txt
    git commit -m "branch" -q
    git push origin feature -q
    git branch dev origin/main >/dev/null
    git push origin dev -q
    printf 'one\nTWO\nthree\nfour\n' >base.txt
    printf 'new one\nnew two\n' >new.txt
    output="$(git lc)" || return 1
    expected="$(printf '\033[32m+4\033[0m \033[31m-1\033[0m')"
    [ "$output" = "$expected" ] || return 1
    output="$(git lc -v)" || return 1
    expected="$(printf 'current\n\033[32m+2\033[0m \033[31m-1\033[0m base.txt\n\033[32m+2\033[0m \033[31m-0\033[0m new.txt\n\033[32m+4\033[0m \033[31m-1\033[0m total\n\nbranch (origin/main)\n\033[32m+2\033[0m \033[31m-0\033[0m branch.txt\n\033[32m+2\033[0m \033[31m-0\033[0m total\n\nbranch + current\n\033[32m+6\033[0m \033[31m-1\033[0m total')"
    [ "$output" = "$expected" ] || return 1
    output="$(git lc -v dev)" || return 1
    printf '%s\n' "$output" | command grep -F -- "branch (origin/dev)" >/dev/null || return 1
    git add base.txt
    printf 'changed other\n' >other.txt
    output="$(git lc)" || return 1
    expected="$(printf '\033[32m+2\033[0m \033[31m-1\033[0m')"
    [ "$output" = "$expected" ] || return 1
    output="$(git lc -v)" || return 1
    expected="$(printf 'current\n\033[32m+2\033[0m \033[31m-1\033[0m base.txt\n\033[32m+2\033[0m \033[31m-1\033[0m total\n\nbranch (origin/main)\n\033[32m+2\033[0m \033[31m-0\033[0m branch.txt\n\033[32m+2\033[0m \033[31m-0\033[0m total\n\nbranch + current\n\033[32m+4\033[0m \033[31m-1\033[0m total')"
    [ "$output" = "$expected" ] || return 1
    if git lc dev >/dev/null 2>&1; then
      return 1
    fi
    if git lc --bad >/dev/null 2>&1; then
      return 1
    fi
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_yolo() {
  local repo remote project_dir local_head remote_before remote_head subject content worktree_status output author email color
  repo="$(make_tmp_dir)" || return 1
  remote="$repo/origin.git"
  project_dir="$repo/project"
  git init --bare -q "$remote"
  mkdir -p "$project_dir"
  (
    cd "$project_dir" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    printf 'malai\n' >malai.txt
    git add malai.txt
    GIT_AUTHOR_NAME="Haki Malai" GIT_AUTHOR_EMAIL="haki@example.com" GIT_COMMITTER_NAME="Haki Malai" GIT_COMMITTER_EMAIL="haki@example.com" git commit -m "malai identity" -q
    git branch -M main
    git remote add origin "$remote"
    git push -u origin main -q
    remote_before="$(git --git-dir="$remote" rev-parse main)" || return 1
    printf 'changed\n' >base.txt
    output="$(git yolo 2>&1)" || return 1
    worktree_status="$(git status --short)"
    [ -z "$worktree_status" ] || return 1
    local_head="$(git rev-parse HEAD)"
    remote_head="$(git --git-dir="$remote" rev-parse main)"
    [ "$remote_head" = "$remote_before" ] || return 1
    [ "$local_head" != "$remote_head" ] || return 1
    subject="$(git show --format=%s --no-patch HEAD)"
    [ "$subject" = "malai identity" ] || return 1
    content="$(git show HEAD:base.txt)"
    [ "$content" = "changed" ] || return 1
    printf 'staged change\n' >base.txt
    git add base.txt
    printf 'unstaged change\n' >malai.txt
    output="$(git yolo 2>&1)" || return 1
    worktree_status="$(git status --short)"
    [ "$worktree_status" = " M malai.txt" ] || return 1
    subject="$(git show --format=%s --no-patch HEAD)"
    [ "$subject" = "malai identity" ] || return 1
    content="$(git show HEAD:base.txt)"
    [ "$content" = "staged change" ] || return 1
    content="$(git show HEAD:malai.txt)"
    [ "$content" = "malai" ] || return 1
    command git checkout -- malai.txt
    worktree_status="$(git status --short)"
    [ -z "$worktree_status" ] || return 1
    printf 'changed again\n' >base.txt
    printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-commit
    chmod +x .git/hooks/pre-commit
    printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-push
    chmod +x .git/hooks/pre-push
    output="$(git yolo -f 2>&1)" || return 1
    worktree_status="$(git status --short)"
    [ -z "$worktree_status" ] || return 1
    local_head="$(git rev-parse HEAD)"
    remote_head="$(git --git-dir="$remote" rev-parse main)"
    [ "$local_head" = "$remote_head" ] || return 1
    subject="$(git show --format=%s --no-patch HEAD)"
    [ "$subject" = "malai identity" ] || return 1
    content="$(git show HEAD:base.txt)"
    [ "$content" = "changed again" ] || return 1
    author="$(git show --format=%an --no-patch HEAD)"
    email="$(git show --format=%ae --no-patch HEAD)"
    [ "$author" = "Haki Malai" ] || return 1
    [ "$email" = "haki@example.com" ] || return 1
    color="$(_shellrc_prompt_color_codes)"
    color="${color%% *}"
    printf '%s\n' "$output" | command grep -F -- "Commiter identity: " >/dev/null || return 1
    printf '%s\n' "$output" | command grep -F -- "$(printf '\033[0;1;38;5;%smHaki Malai\033[0m <haki@example.com>' "${color:-178}")" >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_push_force_uses_lease() {
  local repo remote project_dir other_dir remote_before remote_after local_head
  repo="$(make_tmp_dir)" || return 1
  remote="$repo/origin.git"
  project_dir="$repo/project"
  other_dir="$repo/other"
  git init --bare -q "$remote"
  mkdir -p "$project_dir"
  (
    cd "$project_dir" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    git remote add origin "$remote"
    git push -u origin main -q
    git clone -q "$remote" "$other_dir"
    (
      cd "$other_dir" || return 1
      git config user.email "other@example.com"
      git config user.name "Other User"
      printf 'remote\n' >remote.txt
      git add remote.txt
      git commit -m "remote" -q
      git push origin main -q
    ) || return 1
    remote_before="$(git --git-dir="$remote" rev-parse main)" || return 1
    printf 'local\n' >local.txt
    git add local.txt
    git commit -m "local" -q
    git push -f origin main >/dev/null 2>&1 && return 1
    remote_after="$(git --git-dir="$remote" rev-parse main)" || return 1
    [ "$remote_after" = "$remote_before" ] || return 1
    git push --force origin main >/dev/null 2>&1 && return 1
    remote_after="$(git --git-dir="$remote" rev-parse main)" || return 1
    [ "$remote_after" = "$remote_before" ] || return 1
    git fetch origin main -q
    printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-push
    chmod +x .git/hooks/pre-push
    git push -f origin main >/dev/null 2>&1 || return 1
    local_head="$(git rev-parse main)" || return 1
    remote_after="$(git --git-dir="$remote" rev-parse main)" || return 1
    [ "$remote_after" = "$local_head" ] || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_stash_includes_untracked() {
  local repo repo_path
  repo="$(make_tmp_dir)" || return 1
  repo_path="$repo/project"
  mkdir -p "$repo_path"
  (
    cd "$repo_path" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >base.txt
    git add base.txt
    git commit -m "base" -q
    printf 'change\n' >>base.txt
    printf 'scratch\n' >untracked.txt
    git stash -m "capture all" >/dev/null || return 1
    [ ! -f untracked.txt ] || return 1
    git stash show --name-only --include-untracked stash@{0} | command grep -Fx -- "untracked.txt" >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_git_cdx_apply() {
  local not_repo project repo source worktree_root output
  repo="$(make_tmp_dir)" || return 1
  project="$repo/example-project"
  not_repo="$repo/not-a-repo"
  worktree_root="$HOME/.codex/worktrees/c5de"
  source="$worktree_root/example-project"
  rm -rf "$worktree_root"
  mkdir -p "$project" "$not_repo" "$source" || { rm -rf "$repo" "$worktree_root"; return 1; }

  (
    cd "$project" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >app.txt
    git add app.txt
    git commit -m "base" -q

    cd "$source" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    printf 'base\n' >app.txt
    git add app.txt
    git commit -m "base" -q
    printf 'changed\n' >app.txt
    printf 'new file\n' >untracked.txt

    cd "$not_repo" || return 1
    if output="$(git cdx apply c5de 2>&1)"; then
      return 1
    fi
    printf '%s\n' "$output" | command grep -F -- "not a git repo" >/dev/null || return 1

    cd "$project" || return 1
    git cdx apply c5de || return 1
    [ "$(cat app.txt)" = "changed" ] || return 1
    [ "$(cat untracked.txt)" = "new file" ] || return 1
    [ -s /tmp/c5de.patch ] || return 1
    if git cdx apply "bad/id" >/dev/null 2>&1; then
      return 1
    fi
  ) || { rm -rf "$repo" "$worktree_root"; return 1; }

  rm -rf "$repo" "$worktree_root"
}

test_git_cdx_list() {
  local clean_worktree detached_worktree expected not_repo output project repo verbose_output
  repo="$(make_tmp_dir)" || return 1
  project="$repo/project with spaces"
  clean_worktree="$repo/clean worktree"
  detached_worktree="$repo/detached worktree"
  not_repo="$repo/not-a-repo"
  mkdir -p "$project" "$not_repo" || { rm -rf "$repo"; return 1; }

  (
    cd "$project" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    git branch -M main
    printf 'base\n' >tracked.txt
    git add tracked.txt
    git commit -m "base" -q
    command git worktree add -q --detach "$detached_worktree" HEAD
    command git worktree add -q -b clean-branch "$clean_worktree" HEAD
    project="$(command git rev-parse --show-toplevel)"
    clean_worktree="$(command git -C "$clean_worktree" rev-parse --show-toplevel)"
    detached_worktree="$(command git -C "$detached_worktree" rev-parse --show-toplevel)"

    printf 'first\n' >first.tsx
    printf 'second\n' >second.tsx
    printf 'notes\n' >notes.md
    git add first.tsx second.tsx notes.md
    printf 'detached change\n' >>"$detached_worktree/tracked.txt"
    printf 'untracked\n' >"$detached_worktree/untracked.tsx"
    printf 'notes\n' >"$detached_worktree/notes.md"

    cd "$clean_worktree" || return 1
    output="$(git cdx list)" || return 1
    expected="$(printf '\033[1;36m%s\033[0m' "$project")"
    printf '%s\n' "$output" | command grep -F -- "$expected" | command grep -F -- "[main]" >/dev/null || return 1
    expected="$(printf '\033[1;33m2\033[0m \033[36m.tsx\033[0m  \033[1;33m1\033[0m \033[36m.md\033[0m  \033[2m(3 changes)\033[0m')"
    printf '%s\n' "$output" | command grep -F -- "$expected" >/dev/null || return 1
    expected="$(printf '\033[1;36m%s\033[0m' "$detached_worktree")"
    printf '%s\n' "$output" | command grep -F -- "$expected" | command grep -F -- "(detached HEAD)" >/dev/null || return 1
    expected="$(printf '\033[1;33m1\033[0m \033[36m.md\033[0m  \033[1;33m1\033[0m \033[36m.tsx\033[0m  \033[1;33m1\033[0m \033[36m.txt\033[0m  \033[2m(3 changes)\033[0m')"
    printf '%s\n' "$output" | command grep -F -- "$expected" >/dev/null || return 1
    ! printf '%s\n' "$output" | command grep -Fq -- "first.tsx" || return 1
    ! printf '%s\n' "$output" | command grep -Fq -- "$clean_worktree" || return 1

    verbose_output="$(git cdx list -v)" || return 1
    expected="$(printf '\033[32mA  first.tsx\033[0m')"
    printf '%s\n' "$verbose_output" | command grep -F -- "$expected" >/dev/null || return 1
    expected="$(printf '\033[33m M tracked.txt\033[0m')"
    printf '%s\n' "$verbose_output" | command grep -F -- "$expected" >/dev/null || return 1
    expected="$(printf '\033[36m?? untracked.tsx\033[0m')"
    printf '%s\n' "$verbose_output" | command grep -F -- "$expected" >/dev/null || return 1
    ! printf '%s\n' "$verbose_output" | command grep -Fq -- "(3 changes)" || return 1
    [ "$(git cdx list --verbose)" = "$verbose_output" ] || return 1
    ! printf '%s\n' "$verbose_output" | command grep -Fq -- "$clean_worktree" || return 1
    if git cdx list unexpected >/dev/null 2>&1; then
      return 1
    fi

    cd "$not_repo" || return 1
    if output="$(git cdx list 2>&1)"; then
      return 1
    fi
    printf '%s\n' "$output" | command grep -F -- "not a git repo" >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  rm -rf "$repo"
}

test_clip_backend() {
  reset_clip_capture
  printf 'hello clip\n' | clip || return 1
  local content
  content="$(clip_contents)"
  [ "$content" = "hello clip" ] || return 1
}

test_lsclip_tree() {
  local repo project_dir
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir/dir/sub" "$project_dir/node_modules"
  printf 'file a\n' >"$project_dir/a.txt"
  printf 'nested\n' >"$project_dir/dir/sub/nested.txt"
  printf 'skip\n' >"$project_dir/node_modules/ignored.js"
  (
    cd "$project_dir" || return 1
    git init -q
    git add a.txt dir/sub/nested.txt node_modules/ignored.js
    reset_clip_capture
    lsclip >/dev/null || return 1
  ) || return 1

  local output
  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== GIT TREE: $project_dir ===" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -Fx -- "./" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "a.txt" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "dir/sub/" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "    nested.txt" >/dev/null || return 1
  ! printf '%s\n' "$output" | command grep -Fq -- "node_modules" || return 1
  rm -rf "$repo"
}

test_lsclip_max_depth() {
  local repo project_dir
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir/dir/sub"
  printf 'root\n' >"$project_dir/root.txt"
  printf 'nested\n' >"$project_dir/dir/sub/nested.txt"
  (
    cd "$project_dir" || return 1
    git init -q
    git add root.txt dir/sub/nested.txt
    reset_clip_capture
    lsclip --max-depth 1 >/dev/null || return 1
  ) || return 1

  local output
  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "root.txt" >/dev/null || return 1
  ! printf '%s\n' "$output" | command grep -Fq -- "nested.txt" || return 1
  rm -rf "$repo"
}

test_lsclip_dir_arg() {
  local repo project_dir output
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir/dir"
  printf 'root\n' >"$project_dir/root.txt"
  printf 'inner\n' >"$project_dir/dir/inner.txt"
  (
    cd "$repo" || return 1
    (
      cd "$project_dir" || return 1
      git init -q
      git add root.txt dir/inner.txt
    ) || return 1
    reset_clip_capture
    lsclip ./project >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== GIT TREE: $project_dir ===" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "root.txt" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "dir/" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "inner.txt" >/dev/null || { rm -rf "$repo"; return 1; }
  rm -rf "$repo"
}

test_lsclip_non_git() {
  local dir
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    reset_clip_capture
    lsclip >/dev/null 2>&1
  )
  local rc=$?
  rm -rf "$dir"
  [ "$rc" -ne 0 ]
}

test_lscatclip_git() {
  local repo project_dir
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir"
  printf 'alpha\nbeta\n' >"$project_dir/keep.txt"
  printf 'ignore me\n' >"$project_dir/skip.log"
  (
    cd "$project_dir" || return 1
    git init -q
    git add keep.txt skip.log
    reset_clip_capture
    lscatclip --git --in '*.txt' --out 'skip*' >/dev/null || return 1
  ) || return 1

  local output
  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== $project_dir ===" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "----- keep.txt -----" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "alpha" >/dev/null || return 1
  ! printf '%s\n' "$output" | command grep -Fq -- "skip.log" || return 1
  rm -rf "$repo"
}

test_lscatclip_diff() {
  local repo project_dir output
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir"
  printf 'base\n' >"$project_dir/base.txt"
  (
    cd "$project_dir" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    git checkout -b feature -q
    printf 'change\n' >>"$project_dir/base.txt"
    printf 'new\n' >"$project_dir/new.txt"
    git add new.txt
    reset_clip_capture
    lscatclip --diff --in '*.txt' >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== $project_dir ===" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "----- base.txt -----" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "----- new.txt -----" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "=== GIT DIFF: main ===" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "diff --git a/base.txt b/base.txt" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "diff --git a/new.txt b/new.txt" >/dev/null || { rm -rf "$repo"; return 1; }
  rm -rf "$repo"
}

test_lscatclip_diff_main_branch() {
  local repo project_dir output
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir"
  printf 'base\n' >"$project_dir/base.txt"
  (
    cd "$project_dir" || return 1
    git init -q
    git config user.email "test@example.com"
    git config user.name "Test User"
    git add base.txt
    git commit -m "base" -q
    git branch -M main
    printf 'worktree\n' >>"$project_dir/base.txt"
    printf 'scratch\n' >"$project_dir/untracked.txt"
    reset_clip_capture
    lscatclip --diff --in '*.txt' >/dev/null || return 1
  ) || { rm -rf "$repo"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== $project_dir ===" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "----- base.txt -----" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "----- untracked.txt -----" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "=== GIT DIFF: main ===" >/dev/null || { rm -rf "$repo"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "diff --git a/base.txt b/base.txt" >/dev/null || { rm -rf "$repo"; return 1; }
  rm -rf "$repo"
}

test_lscatclip_tree() {
  local dir
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    mkdir -p src/lib
    printf 'root\n' >README.md
    printf 'inner\n' >src/lib/file.ts
    reset_clip_capture
    lscatclip --glob '*.md' --glob '*.ts' --tree >/dev/null || return 1
  ) || return 1

  local output
  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== FILE TREE: $dir ===" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -Fx -- "./" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "src/lib/" >/dev/null || return 1
  printf '%s\n' "$output" | command grep -F -- "----- README.md -----" >/dev/null || return 1
  rm -rf "$dir"
}

test_lscatclip_max_depth() {
  local dir
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    mkdir -p nested/deeper
    printf 'root\n' >root.txt
    printf 'inside\n' >nested/deeper/inner.txt
    reset_clip_capture
    lscatclip --glob '*.txt' --max-depth 1 >/dev/null || return 1
  ) || return 1

  local output
  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "----- root.txt -----" >/dev/null || return 1
  ! printf '%s\n' "$output" | command grep -Fq -- "inner.txt" || return 1
  rm -rf "$dir"
}

test_lscatclip_dir_arg() {
  local base target output
  base="$(make_tmp_dir)" || return 1
  target="$base/work"
  mkdir -p "$target/docs" "$target/bin"
  printf 'readme\n' >"$target/docs/readme.md"
  printf 'ignore\n' >"$target/bin/app.js"
  (
    cd "$base" || return 1
    reset_clip_capture
    lscatclip --glob '*.md' ./work >/dev/null || return 1
  ) || { rm -rf "$base"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "=== $target ===" >/dev/null || { rm -rf "$base"; return 1; }
  printf '%s\n' "$output" | command grep -F -- "----- docs/readme.md -----" >/dev/null || { rm -rf "$base"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "app.js" || { rm -rf "$base"; return 1; }
  rm -rf "$base"
}

test_lscatclip_out() {
  local dir output
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    mkdir -p node_modules deep/node_modules
    printf 'keep\n' >keep.js
    printf 'dep\n' >node_modules/dep.js
    printf 'nested\n' >deep/node_modules/inner.js
    reset_clip_capture
    lscatclip --glob '*.js' --out 'node_modules' >/dev/null || return 1
  ) || { rm -rf "$dir"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "keep.js" >/dev/null || { rm -rf "$dir"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "dep.js" || { rm -rf "$dir"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "inner.js" || { rm -rf "$dir"; return 1; }
  rm -rf "$dir"
}

test_lscatclip_out_dir_glob() {
  local dir output
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    mkdir -p tests/unit
    printf 'keep\n' >keep.js
    printf 'skip\n' >tests/unit/skip.js
    reset_clip_capture
    lscatclip --glob '*.js' --out 'tests/*' >/dev/null || return 1
  ) || { rm -rf "$dir"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "keep.js" >/dev/null || { rm -rf "$dir"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "skip.js" || { rm -rf "$dir"; return 1; }
  rm -rf "$dir"
}

test_lscatclip_includes() {
  local dir output
  dir="$(make_tmp_dir)" || return 1
  (
    cd "$dir" || return 1
    printf 'keep special\n' >keep.txt
    printf 'plain text\n' >skip.txt
    reset_clip_capture
    lscatclip --glob '*.txt' --includes 'special' >/dev/null || return 1
  ) || { rm -rf "$dir"; return 1; }

  output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -F -- "----- keep.txt -----" >/dev/null || { rm -rf "$dir"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "skip.txt" || { rm -rf "$dir"; return 1; }
  rm -rf "$dir"
}

test_lscatclip_dry() {
  local base dir out_file output clip_output
  base="$(make_tmp_dir)" || return 1
  dir="$base/project"
  mkdir -p "$dir" || { rm -rf "$base"; return 1; }
  out_file="$base/out.txt"
  (
    cd "$dir" || return 1
    printf 'keep\n' >keep.txt
    printf 'sentinel\n' | clip || return 1
    lscatclip --glob '*.txt' --dry >"$out_file" || return 1
  ) || { rm -rf "$base"; return 1; }

  output="$(cat "$out_file")"
  clip_output="$(clip_contents)"
  printf '%s\n' "$output" | command grep -E -- "^would copy [0-9]+ lines, [0-9]+ bytes to clipboard$" >/dev/null || { rm -rf "$base"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "----- keep.txt -----" || { rm -rf "$base"; return 1; }
  ! printf '%s\n' "$output" | command grep -Fq -- "keep" || { rm -rf "$base"; return 1; }
  [ "$clip_output" = "sentinel" ] || { rm -rf "$base"; return 1; }
  rm -rf "$base"
}

test_lscatclip_no_matches() {
  local repo project_dir
  repo="$(make_tmp_dir)" || return 1
  project_dir="$repo/project"
  mkdir -p "$project_dir"
  printf 'alpha\n' >"$project_dir/keep.txt"
  (
    cd "$project_dir" || return 1
    git init -q
    git add keep.txt
    reset_clip_capture
    lscatclip --git --in '*.md' >/dev/null 2>&1
  )
  local rc=$?
  rm -rf "$repo"
  [ "$rc" -ne 0 ]
}

test_lstype_lines() {
  local dir out_file output top_ext top_count
  dir="$(make_tmp_dir)" || return 1
  out_file="$dir/out.txt"
  (
    cd "$dir" || return 1
    mkdir -p sub
    printf 'a\nb\nc\nd\n' >sub/app.py
    printf 'x\n' >one.txt
    printf 'y\nz\n' >two.txt
    lstype --limit 2 >"$out_file" || return 1
  ) || { rm -rf "$dir"; return 1; }

  output="$(cat "$out_file")"
  printf '%s\n' "$output" | command grep -F -- '# top 2 file types by lines' >/dev/null || { rm -rf "$dir"; return 1; }
  top_ext="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $2}')"
  top_count="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $1}')"
  [ "$top_ext" = ".py" ] || { rm -rf "$dir"; return 1; }
  [ "$top_count" = "4" ] || { rm -rf "$dir"; return 1; }
  printf '%s\n' "$output" | command grep -F -- $'\t.txt' >/dev/null || { rm -rf "$dir"; return 1; }
  rm -rf "$dir"
}

test_lstype_bytes() {
  local dir out_file output top_ext top_count
  dir="$(make_tmp_dir)" || return 1
  out_file="$dir/out.txt"
  (
    cd "$dir" || return 1
    printf 'aaaaaa' >big.bin
    printf 'bb' >small.txt
    lstype --bytes --limit 1 >"$out_file" || return 1
  ) || { rm -rf "$dir"; return 1; }

  output="$(cat "$out_file")"
  printf '%s\n' "$output" | command grep -F -- '# top 1 file types by bytes' >/dev/null || { rm -rf "$dir"; return 1; }
  top_ext="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $2}')"
  top_count="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $1}')"
  [ "$top_ext" = ".bin" ] || { rm -rf "$dir"; return 1; }
  [ "$top_count" = "6" ] || { rm -rf "$dir"; return 1; }
  rm -rf "$dir"
}

test_lstype_dir_arg() {
  local base target out_file output top_ext top_count
  base="$(make_tmp_dir)" || return 1
  target="$base/proj"
  out_file="$base/out.txt"
  mkdir -p "$target/src"
  printf 'one\ntwo\nthree\n' >"$target/src/app.js"
  printf 'note\n' >"$target/notes.txt"
  (
    cd "$base" || return 1
    lstype --limit 1 "$target" >"$out_file" || return 1
  ) || { rm -rf "$base"; return 1; }

  output="$(cat "$out_file")"
  printf '%s\n' "$output" | command grep -F -- '# top 1 file types by lines' >/dev/null || { rm -rf "$base"; return 1; }
  top_ext="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $2}')"
  top_count="$(printf '%s\n' "$output" | awk -F'\t' 'NR==4 {print $1}')"
  [ "$top_ext" = ".js" ] || { rm -rf "$base"; return 1; }
  [ "$top_count" = "3" ] || { rm -rf "$base"; return 1; }
  rm -rf "$base"
}

test_colima_directories() (
  local tmp project sibling shell_name
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  export HOME="$tmp/home" DOTS_OS=mac DOCKER_CONTEXT=stale
  export COLIMA_HOME="$HOME/.colima" COLIMA_PROFILE=local DOCKER_HOST=stale
  project="$tmp/judge [1]*"
  sibling="$project-copy"
  mkdir -p "$HOME" "$project/sub" "$sibling" || return 1
  ln -s "$project" "$tmp/link" && ln -s "$sibling" "$project/out" || return 1
  . "$DOTS_ROOT/shell/rc/45-colima.sh" || return 1
  [ "$DOCKER_HOST" = unix:///Volumes/External/colima/default/docker.sock ] || return 1
  [ -z "${DOCKER_CONTEXT+x}" ] && [ -z "$(colima-local list)" ] || return 1
  colima-local --help | command grep -F 'Usage: colima-local' >/dev/null || return 1
  ! colima-local allow "$tmp/missing" 2>/dev/null || return 1
  ! colima-local revoke a b 2>/dev/null || return 1
  cd "$project" && colima-local allow || return 1
  [ "$COLIMA_HOME" = "$HOME/.colima" ] && [ "$LIMA_HOME" = "$COLIMA_HOME/_lima" ] || return 1
  colima-local allow "$tmp/link" || return 1
  [ "$(colima-local list)" = "$(pwd -P)" ] || return 1
  cd sub && [ "$DOCKER_HOST" = "unix://$HOME/.colima/local/docker.sock" ] || return 1
  sh -c '[ "$DOCKER_HOST" = "unix://$HOME/.colima/local/docker.sock" ] &&
    [ "$COLIMA_PROFILE" = local ] && [ "$LIMA_HOME" = "$HOME/.colima/_lima" ]' || return 1
  ! cd "$tmp/missing" 2>/dev/null || return 1
  [ "$COLIMA_PROFILE" = local ] || return 1
  pushd "$project/out" >/dev/null && [ "$COLIMA_PROFILE" = default ] || return 1
  popd >/dev/null && [ "$COLIMA_PROFILE" = local ] || return 1

  # A new shell must select from its own cwd even if it inherited the other VM.
  shell_name="${BASH_VERSION:+bash}${ZSH_VERSION:+zsh}"
  "$shell_name" -f -c '
    cd "$1" && . "$DOTS_ROOT/shell/rc/45-colima.sh" &&
      [ "$COLIMA_PROFILE" = default ] && colima-local allow &&
      [ "$COLIMA_PROFILE" = local ]
  ' shell "$sibling" || return 1
  [ "$COLIMA_PROFILE" = local ] || return 1
  colima-local revoke "$project" && [ "$COLIMA_PROFILE" = default ] || return 1
  "$shell_name" -f -c '
    cd "$1" && . "$DOTS_ROOT/shell/rc/45-colima.sh" &&
      [ "$DOCKER_HOST" = "unix://$HOME/.colima/local/docker.sock" ]
  ' shell "$sibling" || return 1
  cd "$sibling" && [ "$COLIMA_PROFILE" = local ] || return 1
  colima-local revoke && [ "$COLIMA_PROFILE" = default ] || return 1
  [ -z "$(colima-local list)" ] && [ ! -e "$HOME/.colima" ]
)

test_colima_storage() (
  local tmp external internal fix
  tmp="$(make_tmp_dir)" || return 1
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export HOME="$tmp/home" DOTS_OS=mac
  export SHELLRC_COLIMA_EXTERNAL_VOLUME="$tmp/external disk" SHELLRC_COLIMA_TEST_LOG="$tmp/calls"
  external="$SHELLRC_COLIMA_EXTERNAL_VOLUME/colima"
  internal="$HOME/.colima"
  fix="$DOTS_ROOT/shell/colima-fix.sh"
  mkdir -p "$external/default" "$internal/local" "$tmp/project" || return 1
  touch "$external/default/colima.yaml" "$internal/local/colima.yaml"
  cat >"$tmp/bin/mount" <<'EOF'
#!/bin/sh
printf 'disk on %s%s (apfs, local)\n' "$SHELLRC_COLIMA_EXTERNAL_VOLUME" "${MOUNT_SUFFIX-2}"
EOF
  cat >"$tmp/bin/colima" <<'EOF'
#!/bin/sh
[ "$LIMA_HOME" = "$COLIMA_HOME/_lima" ] && [ -z "${DOCKER_CONTEXT+x}" ] || exit 98
[ "$DOCKER_HOST" = "unix://$COLIMA_HOME/$COLIMA_PROFILE/docker.sock" ] || exit 99
printf '%s %s\n' "$COLIMA_HOME" "$*" >>"$SHELLRC_COLIMA_TEST_LOG"
EOF
  chmod +x "$tmp/bin/mount" "$tmp/bin/colima"
  export PATH="$tmp/bin:$PATH"
  . "$DOTS_ROOT/shell/rc/45-colima.sh" || return 1
  cd "$tmp/project" || return 1
  export MOUNT_SUFFIX=' (copy)'
  ! colima start 2>/dev/null || return 1
  ! colima-local start 2>/dev/null || return 1
  ! "$fix" 2>/dev/null || return 1
  [ ! -s "$tmp/calls" ] || return 1
  colima-local allow && colima-local start || return 1
  [ "$(cat "$tmp/calls")" = "$internal --profile local start --activate=false" ] || return 1
  _shellrc_colima_update --prompt
  tests__colima_wait && _shellrc_colima_update --prompt || return 1
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  command grep -F "$internal/local/docker.sock" "$tmp/calls" >/dev/null || return 1
  colima-local status >"$tmp/status" || return 1
  command grep -Fx 'Environment: local' "$tmp/status" >/dev/null || return 1
  command grep -Fx 'Health: healthy' "$tmp/status" >/dev/null || return 1
  : >"$tmp/calls"
  ! "$fix" --external 2>/dev/null || return 1
  ! "$fix" --local --external 2>/dev/null || return 1
  [ ! -s "$tmp/calls" ] || return 1
  "$fix" >/dev/null || return 1
  command grep -Fx -- "$internal --profile local stop --force" "$tmp/calls" >/dev/null || return 1
  command grep -Fx -- "$internal --profile local start --activate=false --save-config=false" "$tmp/calls" >/dev/null || return 1
  command grep -F "$internal/local/docker.sock" "$tmp/calls" >/dev/null || return 1
  ! command grep -F "$external" "$tmp/calls" >/dev/null || return 1
  export MOUNT_SUFFIX=''
  : >"$tmp/calls"
  "$fix" --external >/dev/null && [ "$COLIMA_HOME" = "$internal" ] || return 1
  command grep -Fx -- "$external --profile default stop" "$tmp/calls" >/dev/null || return 1
  command grep -F "$external/default/docker.sock" "$tmp/calls" >/dev/null || return 1
  cd .. && [ "$COLIMA_HOME" = "$external" ] || return 1
  colima start || return 1
  command grep -Fx -- "$external start --activate=false" "$tmp/calls" >/dev/null || return 1
  export SHELLRC_COLIMA_TEST_CURL=28
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_COLOR" = 244 ] || return 1
  tests__colima_wait && _shellrc_colima_update --prompt || return 1
  [ "$_SHELLRC_COLIMA_COLOR" = 196 ] || return 1
  ! colima-local status >"$tmp/status" || return 1
  command grep -Fx 'Environment: external' "$tmp/status" >/dev/null || return 1
  command grep -Fx 'Health: unavailable' "$tmp/status" >/dev/null || return 1
  unset SHELLRC_COLIMA_TEST_CURL
  : >"$tmp/calls"
  "$fix" --local >/dev/null && [ "$COLIMA_HOME" = "$external" ] || return 1
  command grep -F "$internal/local/docker.sock" "$tmp/calls" >/dev/null || return 1
  ! command grep -F "$external" "$tmp/calls" >/dev/null
)

tests__colima_fixture() {
  mkdir -p "$1/bin" "$1/storage/default" || return 1
  : >"$1/storage/default/colima.yaml"
  : >"$1/calls"
  cat >"$1/bin/colima" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$SHELLRC_COLIMA_TEST_LOG"
case "$*" in
  '--profile default stop')
    [ "${SHELLRC_COLIMA_TEST_INTERRUPT:-0}" = 0 ] || kill -INT "$PPID"
    exit "${SHELLRC_COLIMA_TEST_STOP:-0}" ;;
  '--profile default stop --force')
    [ "${SHELLRC_COLIMA_TEST_DISCONNECT:-0}" = 0 ] || rm "$COLIMA_HOME/default/colima.yaml"
    exit "${SHELLRC_COLIMA_TEST_FORCE:-0}" ;;
  '--profile default start') exit "${SHELLRC_COLIMA_TEST_START:-0}" ;;
  *) exit 99 ;;
esac
EOF
  cat >"$1/bin/curl" <<'EOF'
#!/bin/sh
printf 'curl %s\n' "$*" >>"$SHELLRC_COLIMA_TEST_LOG"
[ "${SHELLRC_COLIMA_TEST_DELAY:-0}" = 0 ] || sleep "$SHELLRC_COLIMA_TEST_DELAY"
case "$*" in
  *http://localhost/containers/json)
    printf '%s' "${SHELLRC_COLIMA_TEST_CONTAINERS-[]}"
    exit "${SHELLRC_COLIMA_TEST_PORTS_CURL:-0}" ;;
esac
printf '%s' "${SHELLRC_COLIMA_TEST_BODY-OK}"
exit "${SHELLRC_COLIMA_TEST_CURL:-0}"
EOF
  cat >"$1/bin/ps" <<'EOF'
#!/bin/sh
exit "${SHELLRC_COLIMA_TEST_PS:-0}"
EOF
  chmod +x "$1/bin/colima" "$1/bin/curl" "$1/bin/ps"
  ln -s "$(command -v mv)" "$1/bin/mv"
}

# Keep the real plist encoder and file locking. All disk, VM and launchd
# operations are confined to the fixture, including during failed recovery.
tests__autoheal_fixture() {
  mkdir -p "$1/bin" "$1/SSD & data/default" "$1/SSD & data/_lima/colima" "$1/SSD & data/_lima/_disks/colima"
  touch "$1/SSD & data/default/colima.yaml" "$1/SSD & data/_lima/colima/lima.yaml" \
    "$1/SSD & data/_lima/colima/diffdisk" "$1/SSD & data/_lima/_disks/colima/datadisk" "$1/calls"
  echo 123 >"$1/SSD & data/_lima/colima/ha.pid"
  cat >"$1/bin/stub" <<'STUB'
#!/bin/bash
set -eu
case "${0##*/}" in
  launchctl)
    case "$1" in
      print) test -f "$HOME/loaded" ;;
      bootstrap) [ -f "$3" ] && touch "$HOME/loaded" ;;
      bootout) rm "$HOME/loaded" ;;
      *) exit 99 ;;
    esac ;;
  sysctl) echo "${BOOT:-first}" ;;
  df) echo '/dev/disk99 1 1 0 100% /Volumes/Test' ;;
  diskutil)
    printf '{"DeviceNode":"/dev/disk99","Internal":%s,"Writable":true,"VolumeUUID":"%s"}\n' "${INTERNAL:-false}" "${DISK_ID:-original}" ;;
  stat)
    case "$2" in
      %i) echo "${ATTACH:-1}" ;;
      %r) /usr/bin/stat -Lf %d "$HOME" ;;
      *) exec /usr/bin/stat "$@" ;;
    esac ;;
  sleep)
    if [ -f "$HOME/transient" ]; then rm -f "$HOME/down"; fi ;;
  ps) exit 0 ;;
  curl)
    [ ! -f "$HOME/down" ] || exit 28
    case "$*" in
      */_ping) echo OK ;;
      */containers/json)
        if [ -f "$HOME/forward" ]; then
          echo '[{"Ports":[{"Type":"tcp","PrivatePort":4566,"PublicPort":14566}]}]'
        else echo '[]'; fi ;;
      */_localstack/health) exit 28 ;;
      *) exit 99 ;;
    esac ;;
  colima)
    echo "$*" >>"$HOME/calls"
    [ "$COLIMA_HOME" = "$HOME/SSD & data" ] && [ "$LIMA_HOME" = "$COLIMA_HOME/_lima" ] || exit 99
    case "$*" in
      '--profile default stop')
        if [ -f "$HOME/unplug" ]; then mv "$COLIMA_HOME" "$HOME/offline"; fi ;;
      '--profile default stop --force') ;;
      '--profile default start --activate=false --save-config=false')
        [ ! -f "$HOME/fail" ] || exit 7
        rm -f "$HOME/down" "$HOME/forward"
        echo 456 >"$LIMA_HOME/colima/ha.pid" ;;
      *) exit 99 ;;
    esac ;;
esac
STUB
  chmod +x "$1/bin/stub"
  local cmd
  for cmd in launchctl sysctl df diskutil stat sleep ps curl colima; do
    ln -s stub "$1/bin/$cmd" || return 1
  done
}

test_colima_autoheal() (
  local tmp
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  tmp="$(cd "$tmp" && pwd -P)" || return 1
  tests__autoheal_fixture "$tmp" || return 1
  HOME="$tmp" PATH="$tmp/bin:$PATH" /bin/bash -s -- "$DOTS_ROOT/shell/colima-autoheal.sh" <<'CHECKS'
set -eu
auto="$1"
export COLIMA_HOME="$HOME/SSD & data"
label=local.shellrc.colima-autoheal
plist="$HOME/Library/LaunchAgents/$label.plist"
state="$HOME/Library/Application Support/$label"
pidfile="$COLIMA_HOME/_lima/colima/ha.pid"
reject() {
  if "$@" >"$HOME/output" 2>&1; then echo "Unexpected success: $*"; exit 1; fi
}
reject "$auto" enable extra
INTERNAL=true reject "$auto" enable
[ ! -f "$plist" ]
mv "$COLIMA_HOME/_lima/_disks/colima/datadisk" "$HOME/backup"
reject "$auto" enable
[ ! -e "$COLIMA_HOME/_lima/_disks/colima/datadisk" ]
mv "$HOME/backup" "$COLIMA_HOME/_lima/_disks/colima/datadisk"
"$auto" enable
"$auto" enable
agent="$(plutil -extract ProgramArguments.0 raw "$plist")"
[ -x "$agent" ]
[ "$(plutil -extract ShellrcScript raw "$state/Colima Autoheal.app/Contents/Info.plist")" = "$auto" ]
[ "$(plutil -extract StartOnMount raw "$plist")" = true ]
[ "$(plutil -extract EnvironmentVariables.COLIMA_HOME raw "$plist")" = "$COLIMA_HOME" ]
"$auto" status | grep 'Health: healthy'
reject lockf -k "$state/lock" "$auto" check
grep 'already in progress' "$HOME/output"

# Directory metadata can be visible even when the background job cannot open files.
if [ "$UID" != 0 ]; then
  chmod 000 "$COLIMA_HOME/default/colima.yaml"
  SHELLRC_COLIMA_UUID=original reject "$agent"
  chmod 600 "$COLIMA_HOME/default/colima.yaml"
  reject "$auto" status
  grep 'Removable Volumes' "$HOME/output"
  SHELLRC_COLIMA_UUID=original "$agent"
  "$auto" status | grep 'Health: healthy'
fi

# An ordinary outage, a healthy replug and a transient fault must all be inert.
touch "$HOME/down"
reject "$auto" check
rm "$HOME/down"
export ATTACH=2
"$auto" check
export ATTACH=3
touch "$HOME/down" "$HOME/transient"
"$auto" check
rm "$HOME/transient"
[ ! -s "$HOME/calls" ]

# A missing or replaced disk must never fall back to the shell's local VM.
mv "$COLIMA_HOME" "$HOME/offline"
reject "$auto" check
[ ! -e "$COLIMA_HOME" ]
mv "$HOME/offline" "$COLIMA_HOME"
touch "$HOME/down"
DISK_ID=other reject "$auto" check
INTERNAL=true reject "$auto" check
[ ! -s "$HOME/calls" ]
COLIMA_HOME="$HOME/.colima" COLIMA_PROFILE=local SHELLRC_COLIMA_UUID=original "$agent"
[ ! -e "$HOME/.colima" ]
[ "$(wc -l <"$HOME/calls")" -eq 3 ]
"$auto" status | grep 'Last recovery: .* succeeded'
"$auto" logs | grep 'default profile recovered'

# Silent forward, cooldown, one failed start, and no retry on the same mount.
touch "$HOME/forward"
export ATTACH=4
reject "$auto" check
grep cooldown "$HOME/output"
[ "$(wc -l <"$HOME/calls")" -eq 3 ]
rm "$state/last"
touch "$HOME/fail"
reject "$auto" check
"$auto" logs | grep 'failed (exit 7)'
rm "$state/last"
reject "$auto" check
[ "$(wc -l <"$HOME/calls")" -eq 6 ]

# A clean stop, stale PID alone or a new boot must not revive the machine.
rm "$pidfile" "$HOME/forward" "$HOME/fail"
touch "$HOME/down"
export ATTACH=6
"$auto" check | grep stopped
echo 789 >"$pidfile"
reject "$auto" check
export ATTACH=7
reject "$auto" check
rm "$HOME/down"
"$auto" check
export ATTACH=8 BOOT=second
touch "$HOME/down"
reject "$auto" check
[ "$(wc -l <"$HOME/calls")" -eq 6 ]

# Loss after stop must prevent even the force-stop command from running.
rm "$HOME/down"
"$auto" check
export ATTACH=9
touch "$HOME/down" "$HOME/unplug"
reject "$auto" check
[ "$(wc -l <"$HOME/calls")" -eq 7 ]
[ ! -e "$COLIMA_HOME" ]
"$auto" disable
"$auto" disable
[ ! -e "$plist" ]
[ ! -e "$HOME/loaded" ]
[ ! -e "$state/watch" ]
[ ! -e "$agent" ]
mv "$HOME/offline" "$COLIMA_HOME"
reject "$auto" check
[ "$(wc -l <"$HOME/calls")" -eq 7 ]
CHECKS
)

test_colima_fix_recovery() (
  local tmp output rc expected
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage" COLIMA_PROFILE=other
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls"
  if [ -n "${ZSH_VERSION-}" ]; then
    setopt local_options aliases
    unsetopt posixaliases
  fi
  output="$(eval 'colima-fix')" || return 1
  case "$output" in *'Docker is responding'*) :;; *) return 1;; esac
  expected="$(printf '%s\n' '--profile default stop' '--profile default stop --force' '--profile default start')"
  [ "$(sed -n '1,3p' "$tmp/calls")" = "$expected" ] || return 1
  command grep -F -- "--unix-socket $COLIMA_HOME/default/docker.sock http://localhost/_ping" "$tmp/calls" >/dev/null || return 1
  command grep -F -- '--fail --max-time 1' "$tmp/calls" >/dev/null || return 1

  : >"$tmp/calls"
  export SHELLRC_COLIMA_TEST_STOP=3 SHELLRC_COLIMA_TEST_FORCE=4
  output="$("$DOTS_ROOT/shell/colima-fix.sh" 2>&1)" || return 1
  [ "$(sed -n '1,3p' "$tmp/calls")" = "$expected" ] || return 1
  case "$output" in *'force-stop failed; continuing recovery'*) :;; *) return 1;; esac

  : >"$tmp/calls"
  export SHELLRC_COLIMA_TEST_START=7
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 7 ] || return 1
  ! command grep -q '^curl ' "$tmp/calls" || return 1
  unset SHELLRC_COLIMA_TEST_START

  : >"$tmp/calls"
  export SHELLRC_COLIMA_TEST_PS=1
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1
  ! command grep -F -- '--profile default start' "$tmp/calls" || return 1
  unset SHELLRC_COLIMA_TEST_PS

  export SHELLRC_COLIMA_TEST_CONTAINERS=invalid
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1
  ! command grep -F 'default profile recovered' "$tmp/output" || return 1
  unset SHELLRC_COLIMA_TEST_CONTAINERS

  export SHELLRC_COLIMA_TEST_PORTS_CURL=28
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1
  command grep -F 'cannot inspect published container ports' "$tmp/output" >/dev/null || return 1
  unset SHELLRC_COLIMA_TEST_PORTS_CURL

  export SHELLRC_COLIMA_TEST_CURL=28
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1
  command grep -F 'Docker health check failed' "$tmp/output" >/dev/null || return 1
  unset SHELLRC_COLIMA_TEST_CURL
  export SHELLRC_COLIMA_TEST_BODY=unexpected
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1

  : >"$tmp/calls"
  export SHELLRC_COLIMA_TEST_INTERRUPT=1
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 130 ] || return 1
  [ "$(cat "$tmp/calls")" = '--profile default stop' ] || return 1
)

test_colima_fix_preconditions() (
  local tmp rc
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/missing storage"
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls"
  "$DOTS_ROOT/shell/colima-fix.sh" --help >"$tmp/output" || return 1
  command grep -F 'Usage: colima-fix' "$tmp/output" >/dev/null || return 1
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" --help extra >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || return 1
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] && [ ! -e "$COLIMA_HOME" ] && [ ! -s "$tmp/calls" ] || return 1
  command grep -F 'storage/configuration unavailable' "$tmp/output" >/dev/null || return 1
  export COLIMA_HOME="$tmp/storage" SHELLRC_COLIMA_TEST_DISCONNECT=1
  rc=0
  "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || return 1
  ! command grep -F -- '--profile default start' "$tmp/calls" || return 1
  : >"$tmp/calls"
  : >"$tmp/storage/default/colima.yaml"
  unset SHELLRC_COLIMA_TEST_DISCONNECT

  # Invoke Bash directly with an isolated PATH so installed tools cannot mask missing dependencies.
  local bash_bin jq_bin nc_bin
  bash_bin="$(command -v bash)"
  jq_bin="$(command -v jq)"
  nc_bin="$(command -v nc)"
  export PATH="$tmp/bin" COLIMA_HOME="$tmp/storage"
  /bin/rm "$tmp/bin/curl"
  rc=0
  "$bash_bin" "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 127 ] && [ ! -s "$tmp/calls" ] || return 1
  /usr/bin/grep -F 'required command not found: curl' "$tmp/output" >/dev/null || return 1
  /bin/ln -s /usr/bin/true "$tmp/bin/curl"
  rc=0
  "$bash_bin" "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 127 ] && [ ! -s "$tmp/calls" ] || return 1
  /usr/bin/grep -F 'required command not found: jq' "$tmp/output" >/dev/null || return 1
  /bin/ln -s "$jq_bin" "$tmp/bin/jq"
  rc=0
  "$bash_bin" "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 127 ] && [ ! -s "$tmp/calls" ] || return 1
  /usr/bin/grep -F 'required command not found: nc' "$tmp/output" >/dev/null || return 1
  /bin/ln -s "$nc_bin" "$tmp/bin/nc"
  /bin/rm "$tmp/bin/ps"
  rc=0
  "$bash_bin" "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 127 ] && [ ! -s "$tmp/calls" ] || return 1
  /usr/bin/grep -F 'required command not found: ps' "$tmp/output" >/dev/null || return 1
  /bin/rm "$tmp/bin/colima"
  rc=0
  "$bash_bin" "$DOTS_ROOT/shell/colima-fix.sh" >"$tmp/output" 2>&1 || rc=$?
  [ "$rc" -eq 127 ] || return 1
  /usr/bin/grep -F 'required command not found: colima' "$tmp/output" >/dev/null || return 1
  export PATH=/usr/bin:/bin
)

# /** Exercise process selection and protocol responses without touching live Colima.
#  * @returns Success only when cleanup and silent-tunnel regressions pass.
#  */
test_colima_health_protocols() (
  local tmp
  tmp="$(make_tmp_dir)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  bash -s -- "$DOTS_ROOT/shell/colima-health.sh" "$tmp" <<'SHELLTEST'
set -eu
. "$1"
fixture="$2"
mkdir "$fixture/storage space"
fixture_instance="$(cd "$fixture/storage space" && pwd -L)/_lima/colima"
mode=normal
printf '0' >"$fixture/ps-count"
: >"$fixture/kills"

# /** Supply process snapshots without inspecting or signaling live processes.
#  * @returns Fixture process rows, or a simulated inspection failure.
#  */
ps() {
  local count
  count="$(<"$fixture/ps-count")"
  count=$((count + 1))
  printf '%s' "$count" >"$fixture/ps-count"
  [ "$mode" != inspection-failure ] || return 1
  if [ "$mode" = hostagent ]; then
    printf '%s 99 /usr/bin/limactl hostagent --pidfile %s/ha.pid --socket x\n' "$UID" "$fixture_instance"
  fi
  if [ ! -f "$fixture/killed" ] && { [ "$mode" != reused ] || [ "$count" -eq 1 ]; }; then
    printf '%s 101 ssh: %s/ssh.sock [mux]   \n' "$UID" "$fixture_instance"
  fi
  printf '%s 102 ssh: %s/ssh.sock [mux]\n' "$((UID + 1))" "$fixture_instance"
  printf '%s 103 ssh: %s-other/ssh.sock [mux]\n' "$UID" "$fixture_instance"
}

# /** Record signals instead of sending them.
#  * @param $* Signal and process ID.
#  * @returns Success with optional simulated process disappearance.
#  */
kill() {
  printf '%s\n' "$*" >>"$fixture/kills"
  [ "$mode" = lingering ] || : >"$fixture/killed"
}

# /** Skip retry delays in deterministic fixtures.
#  * @param $1 Requested delay.
#  * @returns Success.
#  */
sleep() { :; }

colima_health_cleanup "$fixture/storage space"
[ "$(<"$fixture/kills")" = '-TERM 101' ]
rm -f "$fixture/killed"
: >"$fixture/kills"
colima_health_cleanup "$fixture/storage space" local
[ ! -s "$fixture/kills" ]
fixture_instance="$fixture_instance-local"
colima_health_cleanup "$fixture/storage space" local
[ "$(<"$fixture/kills")" = '-TERM 101' ]
fixture_instance="${fixture_instance%-local}"
for mode in reused hostagent lingering inspection-failure; do
  rm -f "$fixture/killed"
  : >"$fixture/kills"
  printf '0' >"$fixture/ps-count"
  if [ "$mode" = reused ]; then
    colima_health_cleanup "$fixture/storage space"
    [ ! -s "$fixture/kills" ]
  else
    if colima_health_cleanup "$fixture/storage space" >"$fixture/error" 2>&1; then exit 1; fi
    case "$mode" in
      hostagent) grep -q 'host agent is still running' "$fixture/error"; [ ! -s "$fixture/kills" ] ;;
      lingering) grep -q 'refusing startup' "$fixture/error" ;;
    esac
  fi
done

# /** Capture raw request bytes and emulate responsive, invalid, or silent peers.
#  * @param $* Netcat options, host, and port.
#  * @returns Fixture connection status and response bytes.
#  */
nc() {
  [ "$1 $2" = '-w 1' ] || return 99
  printf '%s\n' "$*" >>"$fixture/nc-calls"
  od -An -tx1 | tr -d ' \n' >"$fixture/request"
  printf '%s' "$reply"
  return "${nc_status:-0}"
}
# /** Supply LocalStack HTTP status and JSON without network access.
#  * @param $* Curl arguments.
#  * @returns Fixture HTTP response or simulated curl failure.
#  */
curl() {
  printf '%s\n' "$*" >"$fixture/curl-call"
  printf '%s' "$http_reply"
  return "${curl_status:-0}"
}
for reply in N S; do colima_health_probe 127.0.0.1 15432 5432; done
[ "$(<"$fixture/request")" = 0000000804d2162f ]
for reply in X ''; do if colima_health_probe 127.0.0.1 15432 5432; then exit 1; fi; done
for reply in $'+PONG\r\n' $'-NOAUTH Authentication required.\r\n'; do
  colima_health_probe 127.0.0.1 16379 6379
done
[ "$(<"$fixture/request")" = 2a310d0a24340d0a50494e470d0a ]
for reply in $'+OK\r\n' ''; do if colima_health_probe 127.0.0.1 16379 6379; then exit 1; fi; done
reply=N nc_status=1
if colima_health_probe 127.0.0.1 15432 5432; then exit 1; fi
unset nc_status
http_reply=$'{"services":{}}\n200'
colima_health_probe ::1 4566 4566
grep -F 'http://[::1]:4566/_localstack/health' "$fixture/curl-call"
for http_reply in $'{"services":{}}\n500' $'{}\n200' $'invalid\n200' ''; do
  if colima_health_probe 127.0.0.1 4566 4566 2>/dev/null; then exit 1; fi
done
http_reply=$'{"services":{}}\n200' curl_status=28
if colima_health_probe 127.0.0.1 4566 4566; then exit 1; fi
unset curl_status

# /** Model nc exiting on early stdin EOF before a delayed reply arrives.
#  * @param $* Netcat options, host, and port.
#  * @returns A protocol response only if the producer keeps stdin open.
#  */
nc() {
  local count reply started
  case "$4" in 15432) count=8; reply=N ;; 16379) count=14; reply=$'+PONG\r\n' ;; esac
  dd bs=1 count="$count" of=/dev/null 2>/dev/null
  started=$SECONDS
  IFS= read -r -t 1 unused || true
  [ "$((SECONDS - started))" -ge 1 ] || return 1
  printf '%s' "$reply"
}
# /** Hold fixture stdin open past Bash 3.2's integer-only read timeout.
#  * @param $1 Requested delay.
#  * @returns Success after the fixture response window.
#  */
sleep() { command sleep 2; }
colima_health_probe 127.0.0.1 15432 5432
colima_health_probe 127.0.0.1 16379 6379
# /** Skip retry delays after the real EOF timing regression.
#  * @param $1 Requested delay.
#  * @returns Success.
#  */
sleep() { :; }
for invalid in '{}' invalid '' '[] []'; do
  if printf '%s' "$invalid" | colima_health_verify 2>/dev/null; then exit 1; fi
done
printf '[]' | colima_health_verify

# /** Record discovered endpoints and simulate transient or persistent failures.
#  * @param $* Host, published port, and container port.
#  * @returns Status selected by the retry fixture.
#  */
colima_health_probe() {
  printf '%s\n' "$*" >>"$fixture/probes"
  case "$mode" in
    silent) return 1 ;;
    transient) mode=healthy; return 1 ;;
  esac
}
mode=healthy
: >"$fixture/probes"
printf '%s' '[{"Ports":[
  {"Type":"tcp","PrivatePort":5432,"PublicPort":15432,"IP":"0.0.0.0"},
  {"Type":"tcp","PrivatePort":6379,"PublicPort":16379,"IP":"127.0.0.1"},
  {"Type":"tcp","PrivatePort":4566,"PublicPort":4566,"IP":"::"},
  {"Type":"tcp","PrivatePort":5432},
  {"Type":"udp","PrivatePort":5432,"PublicPort":15433},
  {"Type":"tcp","PrivatePort":80,"PublicPort":8080}
]}]' | colima_health_verify
[ "$(wc -l <"$fixture/probes" | tr -d ' ')" -eq 3 ]
grep -qx '127.0.0.1 15432 5432' "$fixture/probes"
grep -qx '127.0.0.1 16379 6379' "$fixture/probes"
grep -qx '::1 4566 4566' "$fixture/probes"
container='[{"Ports":[{"Type":"tcp","PrivatePort":5432,"PublicPort":15432}]}]'
mode=transient
: >"$fixture/probes"
printf '%s' "$container" | colima_health_verify
[ "$(wc -l <"$fixture/probes" | tr -d ' ')" -eq 2 ]
mode=silent
: >"$fixture/probes"
if printf '%s' "$container" | colima_health_verify >"$fixture/error" 2>&1; then exit 1; fi
[ "$(wc -l <"$fixture/probes" | tr -d ' ')" -eq 5 ]
grep -q '15432 failed' "$fixture/error"
SHELLTEST
)

# /** Check that first-prompt probes are not suppressed by worker/cache failures.
#  * @returns Success when synchronous checks produce a completed health state.
#  */
test_colima_prompt_sync_races() (
  local tmp
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage"
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls" SHELLRC_COLIMA_TEST_DELAY=0.2
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
  _shellrc_colima_update
  mkdir -p "$tmp/other storage/default"
  COLIMA_HOME="$tmp/other storage"
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  command grep -F -- "$COLIMA_HOME/default/docker.sock" "$tmp/calls" >/dev/null || return 1
  tests__colima_wait || return 1
  unset _SHELLRC_COLIMA_PID
  # Losing the result inside the five-second throttle must not produce '?'.
  rm "$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION"
  _SHELLRC_COLIMA_LAST=$SECONDS
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  local IFS=:
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  # Cache creation and writes are optional for a synchronous result.
  _shellrc_colima_cleanup
  cat >"$tmp/bin/mktemp" <<'EOF'
#!/bin/sh
exit 1
EOF
  chmod +x "$tmp/bin/mktemp"
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  rm "$tmp/bin/mktemp"
  _shellrc_colima_update --sync
  rm -rf "$_SHELLRC_COLIMA_CACHE"
  : >"$_SHELLRC_COLIMA_CACHE"
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
)

tests__colima_wait() {
  local attempt=0
  while kill -0 "$_SHELLRC_COLIMA_PID" 2>/dev/null; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 100 ] || return 1
    sleep 0.02
  done
}

# /** Verify a slow probe never blocks startup or prompts and displays once ready.
#  * @returns Success when pending, healthy, unavailable, and unknown states render correctly.
#  */
test_colima_prompt_initial_check() (
  local tmp expected
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage" COLIMA_PROFILE=other
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls" SHELLRC_COLIMA_TEST_DELAY=0.4
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
  for expected in 46 196; do
    : >"$tmp/calls"
    if [ "$expected" = 196 ]; then export SHELLRC_COLIMA_TEST_CURL=28; fi
    . "$DOTS_ROOT/shell/rc/50-prompt.sh" || return 1
    # Returning while the delayed worker is still alive proves no synchronous wait.
    kill -0 "$_SHELLRC_COLIMA_PID" 2>/dev/null || return 1
    _shellrc_colima_update --prompt
    kill -0 "$_SHELLRC_COLIMA_PID" 2>/dev/null || return 1
    [ -z "${_SHELLRC_COLIMA_VISIBLE-}" ] || return 1
    [ "${_SHELLRC_COLIMA_FIRST_PROMPT-}" = 1 ] || return 1
    tests__colima_wait || return 1
    # Slow remaining startup must reuse the completed result without a second probe.
    if [ "$expected" = 46 ]; then
      printf '%s healthy\n' "$((SECONDS - 5))" >"$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION"
    fi
    _SHELLRC_COLIMA_LAST=$((SECONDS - 5))
    if [ -n "${ZSH_VERSION-}" ]; then _build_prompt 0; else _shellrc_colima_prompt_tick; fi
    [ "$_SHELLRC_COLIMA_COLOR" = "$expected" ] && [ "${_SHELLRC_COLIMA_VISIBLE-}" = '●' ] || return 1
    [ -z "${_SHELLRC_COLIMA_FIRST_PROMPT-}" ] || return 1
    _SHELLRC_COLIMA_LAST=$SECONDS
    _shellrc_colima_update --prompt
    if [ "$expected" = 196 ]; then
      [ "$_SHELLRC_COLIMA_VISIBLE" = '●' ] && [ "$_SHELLRC_COLIMA_COLOR" = 196 ] || return 1
      ! command grep -q /containers/json "$tmp/calls" || return 1
    else
      tests__colima_segment_hidden || return 1
      [ "$(wc -l <"$tmp/calls" | tr -d ' ')" -eq 2 ] || return 1
    fi
    _shellrc_colima_cleanup
  done
  unset SHELLRC_COLIMA_TEST_CURL SHELLRC_COLIMA_TEST_DELAY
  . "$DOTS_ROOT/shell/rc/50-prompt.sh" || return 1
  tests__colima_wait || return 1
  # A completed unknown check is distinct from a pending check and is displayed once.
  printf '%s unknown\n' "$SECONDS" >"$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION"
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] && [ "${_SHELLRC_COLIMA_VISIBLE-}" = '?' ] || return 1
  _shellrc_colima_update --prompt
  tests__colima_segment_hidden || return 1
)

test_colima_prompt_states() (
  local tmp prompt
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage" COLIMA_PROFILE=other
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls"
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID _SHELLRC_COLIMA_FIRST_PROMPT
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] || return 1
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] && [ "$_SHELLRC_COLIMA_ICON" = '●' ] || return 1
  [ "${_SHELLRC_COLIMA_VISIBLE-}" = '●' ] || return 1
  command grep -F -- "$COLIMA_HOME/default/docker.sock" "$tmp/calls" >/dev/null || return 1
  if [ -n "${ZSH_VERSION-}" ]; then
    _SHELLRC_COLIMA_FIRST_PROMPT=1
    _build_prompt 0
    case "$PROMPT" in *'%n%f]-[%F{46}●%f]-['*) :;; *) return 1;; esac
  else
    case "$PS1" in *'\u\[\e[0;37m\]]-${_SHELLRC_COLIMA_VISIBLE+[}\[\e[38;5;${_SHELLRC_COLIMA_COLOR:-244}m\]${_SHELLRC_COLIMA_VISIBLE-}\[\e[0;37m\]${_SHELLRC_COLIMA_VISIBLE+]-}['*) :;; *) return 1;; esac
  fi
  export SHELLRC_COLIMA_TEST_CURL=28
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_COLOR" = 196 ] || return 1
  unset SHELLRC_COLIMA_TEST_CURL
  export SHELLRC_COLIMA_TEST_BODY=invalid
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_COLOR" = 196 ] || return 1

  # Recover, then detect a broken service forward despite a successful Docker ping.
  unset SHELLRC_COLIMA_TEST_BODY
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update --prompt
  tests__colima_wait || return 1
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  export SHELLRC_COLIMA_TEST_CONTAINERS='[{"Ports":[{"Type":"tcp","PrivatePort":4566,"PublicPort":14566}]}]'
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update --prompt
  tests__colima_wait || return 1
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_COLOR" = 196 ] && [ "$_SHELLRC_COLIMA_VISIBLE" = '●' ] || return 1
  [ "$(command grep -c '14566/_localstack/health' "$tmp/calls")" -eq 1 ] || return 1
  unset SHELLRC_COLIMA_TEST_CONTAINERS
  printf '%s unavailable\n' "$((SECONDS - 5))" >"$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION"
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_VISIBLE" = '●' ] || return 1
  tests__colima_wait || return 1
  _shellrc_colima_update --prompt
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] && [ -z "${_SHELLRC_COLIMA_VISIBLE-}" ] || return 1

  # A missing curl is unknown rather than a claim about Docker health.
  local original_path="$PATH"
  /bin/rm "$tmp/bin/curl"
  PATH="$tmp/bin"
  _SHELLRC_COLIMA_LAST=-5
  _shellrc_colima_update
  PATH="$original_path"
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] || return 1
  [ -z "${_SHELLRC_COLIMA_VISIBLE-}" ] || return 1
  tests__colima_segment_hidden || return 1

  # Missing storage fails before any Docker request.
  : >"$tmp/calls"
  COLIMA_HOME="$tmp/missing"
  _shellrc_colima_update --sync
  [ "$_SHELLRC_COLIMA_COLOR" = 196 ] && [ ! -s "$tmp/calls" ] || return 1
)

tests__colima_segment_hidden() {
  local segment
  if [ -n "${ZSH_VERSION-}" ]; then
    _build_prompt 0
    case "$PROMPT" in *'%n%f]-['*) :;; *) return 1;; esac
    case "$PROMPT" in *'?%f]'*|*'●'*|*'[]'*|*']--['*) return 1;; esac
  else
    segment="$(eval "printf '%s' \"$colima\"")"
    case "$segment" in *'?'*|*'[]'*|*']-'*|*'●'*) return 1;; esac
  fi
}

test_colima_prompt_cache() (
  local tmp first_pid first_cache
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage"
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls" SHELLRC_COLIMA_TEST_DELAY=0.4
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID _SHELLRC_COLIMA_FIRST_PROMPT
  _shellrc_colima_update
  first_pid="$_SHELLRC_COLIMA_PID"
  first_cache="$_SHELLRC_COLIMA_CACHE"
  [ ! -f "$first_cache/result.$_SHELLRC_COLIMA_GENERATION" ] || return 1
  kill -0 "$first_pid" 2>/dev/null || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_PID" = "$first_pid" ] || return 1
  [ ! -f "$first_cache/result.$_SHELLRC_COLIMA_GENERATION" ] || return 1
  # Changing storage while a worker is running must discard its eventual result.
  mkdir -p "$tmp/other storage/default"
  COLIMA_HOME="$tmp/other storage"
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_PID" = "$first_pid" ] && [ "$_SHELLRC_COLIMA_ICON" = '?' ] || return 1
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] || return 1
  [ -z "${_SHELLRC_COLIMA_VISIBLE-}" ] || return 1
  tests__colima_segment_hidden || return 1
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_COLOR" = 46 ] || return 1
  [ "$(wc -l <"$tmp/calls" | tr -d ' ')" -eq 4 ] || return 1
  _shellrc_colima_update
  [ "$(wc -l <"$tmp/calls" | tr -d ' ')" -eq 4 ] || return 1
  printf '%s healthy\n' "$((SECONDS - 5))" >"$first_cache/result.$_SHELLRC_COLIMA_GENERATION"
  _SHELLRC_COLIMA_LAST=$((SECONDS - 5))
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] || return 1
  [ -z "${_SHELLRC_COLIMA_VISIBLE-}" ] || return 1
  tests__colima_segment_hidden || return 1
  tests__colima_wait || return 1
  [ "$(wc -l <"$tmp/calls" | tr -d ' ')" -eq 6 ] || return 1
  _shellrc_colima_cleanup
  [ ! -d "$first_cache" ] || return 1
)

test_colima_worker_detached() (
  local tmp other_pid
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; [ -z "${other_pid-}" ] || kill "$other_pid" 2>/dev/null; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage"
  export SHELLRC_COLIMA_TEST_LOG="$tmp/calls" SHELLRC_COLIMA_TEST_DELAY=0.5
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
  sleep 5 >/dev/null 2>&1 &
  other_pid=$!
  _shellrc_colima_update
  kill -0 "$_SHELLRC_COLIMA_PID" 2>/dev/null || return 1
  jobs -l >"$tmp/jobs"
  ! command grep -F -- "$_SHELLRC_COLIMA_PID" "$tmp/jobs" >/dev/null || return 1
  command grep -F -- "$other_pid" "$tmp/jobs" >/dev/null || return 1
  tests__colima_wait || return 1
  _shellrc_colima_update
  [ "$_SHELLRC_COLIMA_COLOR" -eq 46 ] || return 1
)

test_colima_prompt_hooks() (
  local tmp
  tmp="$(make_tmp_dir)" || return 1
  trap '_shellrc_colima_cleanup; rm -rf "$tmp"' EXIT
  tests__colima_fixture "$tmp" || return 1
  export PATH="$tmp/bin:$PATH" COLIMA_HOME="$tmp/storage" SHELLRC_COLIMA_TEST_LOG="$tmp/calls"
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
  if [ -n "${ZSH_VERSION-}" ]; then
    _build_prompt 1
    case "$PROMPT" in *'[✗]'*) :;; *) return 1;; esac
    _build_prompt 0
    case "$PROMPT" in *'[✗]'*) return 1;; esac
    case " ${zshexit_functions[*]} " in *' _shellrc_colima_cleanup '*) :;; *) return 1;; esac
    case " ${precmd_functions[*]} " in *' _shellrc_restore_keys '*) :;; *) return 1;; esac
  else
    case "$PROMPT_COMMAND" in '_shellrc_colima_prompt_tick;'*'_shellrc_auto_env'*) :;; *) return 1;; esac
    false
    _shellrc_colima_prompt_tick
    [ "$_SHELLRC_PROMPT_EXIT_STATUS" -eq 1 ] || return 1
    _shellrc_colima_prompt_tick
    [ "$_SHELLRC_PROMPT_EXIT_STATUS" -eq 0 ] || return 1
  fi
  # Re-sourcing must preserve an existing exit trap and avoid duplicate prompt hooks.
  bash --noprofile --norc -ic '
    trap '\''printf "%s\n" "$?" >"$2/prior-exit"'\'' EXIT
    PROMPT_COMMAND="printf original >/dev/null"
    . "$1/shell/rc/50-prompt.sh"
    . "$1/shell/rc/50-prompt.sh"
    case "$PROMPT_COMMAND" in _shellrc_colima_prompt_tick\;printf*) :;; *) exit 1;; esac
    _shellrc_colima_update
    printf "%s\n" "$_SHELLRC_COLIMA_CACHE" >"$2/cache-path"
    exit 3
  ' bash "$DOTS_ROOT" "$tmp" >"$tmp/child-output" 2>&1 && return 1
  [ "$(cat "$tmp/prior-exit")" = 3 ] || return 1
  [ ! -d "$(cat "$tmp/cache-path")" ] || return 1
)

test_prompt_contains_cat() {
  if [ -n "${BASH_VERSION-}" ]; then
    case "$PS1" in *"🐈"*) :;; *) return 1;; esac
  elif [ -n "${ZSH_VERSION-}" ]; then
    _build_prompt
    case "$PROMPT" in *"🐈"*) :;; *) return 1;; esac
  fi
}

# Check width priority and that a changed tool selection appears on the next prompt.
test_zsh_prompt_fits_versions() (
  [ -n "${ZSH_VERSION-}" ] || return 0
  local tmp full expected py='[%F{226}3.11%f]-' node='[%F{46}v20.0%f]-'
  local npm='[%F{167}10.2%f]-' ip='[%F{99}192.0.2.1%f]-'
  local npm_version=10.2 spare used source_kind
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  cd -- "$tmp" || return 1
  touch app.py app.js
  unset _PY_VERSION_CACHE _NODE_VERSION_CACHE _NPM_VERSION_CACHE _SHELLRC_COLIMA_FIRST_PROMPT
  _SHELLRC_PROMPT_COLOR_CODES='77 88 99'
  _git_branch() { printf '%s\n' main; }
  _shellrc_lan_ip() { printf '%s\n' "${_SHELLRC_LAN_IP_CACHE:-192.0.2.1}"; }
  python3() { printf 'py\n' >>calls; printf 'Python %s\n' "$(<selected-python)"; }
  node() { printf 'node\n' >>calls; printf 'v20.0\n'; }
  npm() { printf 'npm\n' >>calls; printf '%s\n' "$npm_version"; }
  printf '3.11\n' >selected-python
  PROMPT_MAX=1000
  _build_prompt 0
  full=${PROMPT%%$'\n'*}
  case "$full" in *"$ip"*"$py$node$npm"*) :;; *) return 1;; esac
  [ "$(cat calls)" = "$(printf 'py\nnode\nnpm')" ] || return 1

  # Exactly enough room for Python alone. Neither lower-priority tool should run.
  expected=${full/"$ip"/}
  expected=${expected/"$node$npm"/}
  PROMPT_MAX=$(__visible_len "$expected")
  : >calls
  _build_prompt 0
  [ "${PROMPT%%$'\n'*}" = "$expected" ] && [ "$(cat calls)" = py ] || return 1

  # Model the standard npm entry point with a probe-recording interpreter.
  unset -f npm
  mkdir -p npm/bin bin shims
  printf '%s\n' '#!/usr/bin/env node' "require('../lib/cli.js')(process)" >npm/bin/npm-cli.js
  printf '%s\n' '#!/bin/sh' 'echo npm >>calls' 'printf "%s\n" "$npm_version"' >bin/node
  chmod +x npm/bin/npm-cli.js bin/node
  ln -s ../npm/bin/npm-cli.js bin/npm
  export PATH="$PWD/bin:$PATH" npm_version
  expected=${full/"$ip"/}
  expected=${expected/"$npm"/}
  used=$(__visible_len "$expected")
  for spare in 1 2; do
    PROMPT_MAX=$((used + spare))
    : >calls
    _build_prompt 0
    [ "${PROMPT%%$'\n'*}" = "$expected" ] && [ "$(cat calls)" = "$(printf 'py\nnode')" ] || return 1
  done

  # Exactly three spare columns can hold a nonempty value made of prompt escapes.
  npm_version='%B%b'
  npm="[%F{167}${npm_version}%f]-"
  PROMPT_MAX=$((used + 3))
  : >calls
  _build_prompt 0
  case "$PROMPT" in *"$node$npm"*) :;; *) return 1;; esac
  [ "$(cat calls)" = "$(printf 'py\nnode\nnpm')" ] || return 1

  # A custom npm or an existing cached value can truncate the rest of the prompt.
  npm_version='%1<.<abc'
  PROMPT_MAX=$((used + 2))
  for source_kind in function shim cache; do
    case $source_kind in
      function) npm() { printf '%s\n' "$npm_version"; } ;;
      shim) unset -f npm; ln -s ../bin/node shims/npm; PATH="$PWD/shims:$PATH" ;;
      cache) PATH=${PATH#*:}; _NPM_VERSION_CACHE=$npm_version ;;
    esac
    _build_prompt 0
    case "$PROMPT" in *"[%F{167}${npm_version}%f]-"*) :;; *) return 1;; esac
  done
  unset _NPM_VERSION_CACHE

  # Without JS the lower-priority IP is considered, even if it supplies escapes.
  mv app.js app.txt
  _SHELLRC_LAN_IP_CACHE=$npm_version
  PROMPT_MAX=$(( $(__visible_len "${expected/"$node"/}") + 2 ))
  _build_prompt 0
  case "$PROMPT" in *"[%F{99}${npm_version}%f]-"*) :;; *) return 1;; esac
  unset _SHELLRC_LAN_IP_CACHE
  mv app.txt app.js

  # Truncation in a branch name can make the ordinary version fit.
  npm_version=10.2
  _git_branch() { printf '%s\n' '%5<*<FOO'; }
  expected=${expected/main/'%5<*<FOO'}
  PROMPT_MAX=$(( $(__visible_len "$expected") + 1 ))
  _build_prompt 0
  case "$PROMPT" in *"$node"'[%F{167}10.2%f]-'*) :;; *) return 1;; esac

  # Selection can change in place without a cd or PATH change.
  PROMPT_MAX=1000
  printf '3.13\n' >selected-python
  _build_prompt 0
  case "$PROMPT" in *'[%F{226}3.13%f]-'*) :;; *) return 1;; esac
)

test_prompt_username_hash_colors() {
  local username hash hash_prefix expected colors user_color rest time_color ip_color prompt
  username="$(_shellrc_prompt_username)" || return 1
  hash="$(_shellrc_prompt_user_hex "$username")" || return 1
  hash_prefix="${hash}${hash}000000"

  expected="$((16 + (16#${hash_prefix:0:2} % 216)))"
  expected="$expected $((16 + (16#${hash_prefix:2:2} % 216)))"
  expected="$expected $((16 + (16#${hash_prefix:4:2} % 216)))"

  colors="$(_shellrc_prompt_color_codes "$username")" || return 1
  [ "$colors" = "$expected" ] || return 1

  user_color="${colors%% *}"
  rest="${colors#* }"
  time_color="${rest%% *}"
  ip_color="${rest##* }"

  if [ -n "${BASH_VERSION-}" ]; then
    prompt="$PS1"
    printf '%s\n' "$prompt" | command grep -F -- "38;5;${user_color}m\\]\\u" >/dev/null || return 1
    printf '%s\n' "$prompt" | command grep -F -- "38;5;${time_color}m\\]\\A" >/dev/null || return 1
    printf '%s\n' "$prompt" | command grep -F -- "38;5;${ip_color}m\\]" >/dev/null || return 1
  elif [ -n "${ZSH_VERSION-}" ]; then
    PROMPT_MAX=1000
    _build_prompt
    prompt="$PROMPT"
    printf '%s\n' "$prompt" | command grep -F -- "%F{${user_color}}%n%f" >/dev/null || return 1
    printf '%s\n' "$prompt" | command grep -F -- "%F{${time_color}}%*%f" >/dev/null || return 1
    printf '%s\n' "$prompt" | command grep -F -- "%F{${ip_color}}" >/dev/null || return 1
  fi
}

# Allow direct execution for debugging.
if [ "${BASH_SOURCE-}" = "$0" ] 2>/dev/null; then
  tests_suite_main "$@"
fi
