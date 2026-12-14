# User-Facing Command Specifications

## 1) Scope And Assumptions
- This specification describes expected behavior from a user perspective.
- It applies when `shell/rc/init.sh` is sourced in an interactive shell.
- Output checks are pattern-based (stable markers), not strict byte-for-byte snapshots.
- OS-specific commands are marked where behavior differs on macOS vs Linux.
- Internal helper functions are loaded at runtime but are not user-facing contracts.

## 2) Output Matching Rules
- "Pattern" means required text fragments and semantic shape (for example, `copied <N> lines, <M> bytes to clipboard`).
- Dynamic values (paths, counts, bytes, branch names, versions, timestamps) are variable and not exact-match fields.
- For commands without stable output, behavior and side effects are the contract.

## 3) Startup Behavior

### Managed Vim configuration
- Expected behavior:
  - Interactive shell startup uses the shared-file sync to install `shared/.vimrc` as `$HOME/.vimrc` and bundled Gruvbox color/autoload files and provenance under `$HOME/.vim/`.
  - Repository copies are canonical; differing home copies are overwritten on sync. Identical files are skipped, and unrelated files in `$HOME/.vim/` are preserved.
  - Vim enables absolute line numbers, current-line highlighting, five lines of scrolling context, cursor position, partial command display, and editing-mode display.
  - Syntax and file-type plugins/indentation are enabled. Fallback indentation uses four spaces (`tabstop`, `shiftwidth`, and `softtabstop` are `4`, with `expandtab` and `autoindent` enabled); file-type rules may override it.
  - Searches use `incsearch`, `hlsearch`, `ignorecase`, and `smartcase`. Normal-mode `Ctrl-L` clears search highlighting and redraws the screen.
  - Backspace works over indentation, line breaks, and the insertion start. Command completion uses `wildmenu` and `wildmode=longest:full,full`.
  - Mouse capture and persistent undo are disabled.
  - Gruvbox uses a dark background and medium contrast. True color is enabled only when supported by Vim and advertised by `COLORTERM=truecolor` or `24bit`; otherwise terminal color detection is retained, including Gruvbox's 256-color mode.
  - If the Gruvbox color file is absent, Vim opens without a missing-theme error using its default colors. The theme is bundled at the revision recorded in `shared/.vim/gruvbox-source.txt`; startup requires no network access or plugin manager.
- Output pattern:
  - Shared-file sync is quiet during shell startup. Vim displays its normal editor interface with the configured line numbers, syntax colors, and position information.
- Side effects:
  - Sync writes the managed files beneath `$HOME`. Vim edits and saves files through its normal commands.
- Manual verification:
  - Run `shell/shared-sync.sh`, compare the installed files with `shared/`, then open a disposable sample with `vim <sample>`.
  - Check line numbers, dark colors, indentation, search with `/text`, and clearing highlights with `Ctrl-L`. Use `:<number>` to jump to a line, `:number` to print it, `:w` to save, and `:q` to quit; reopen and confirm saved content.
  - Customize the repository copy, rather than `~/.vimrc`, to retain changes across shell startups.

### Directory history variable
- Expected behavior:
  - After a successful `cd`, set `lastDir` to the directory from before the change.
  - After a failed `cd`, leave `lastDir` unchanged.
- Output pattern:
  - Mirrors the shell builtin `cd` output.
- Exit behavior:
  - Mirrors the shell builtin `cd` exit status.
- Side effects:
  - A successful `cd` may update the current shell variable `lastDir`.
- Manual verification:
  - Run `cd /tmp`, then confirm `echo "$lastDir"` prints the directory from which `cd /tmp` was invoked.

### User switch safety
- Expected behavior:
  - During interactive startup, if the current directory is inside another user's home path (`/Users/<user>/...` on macOS or `/home/<user>/...` on Linux), change directory to the current user's home directory when it can be resolved.
  - If the current user, current directory owner segment, or current user's home cannot be resolved, leave the directory unchanged.
- Output pattern:
  - No stdout or stderr expected.
- Exit behavior:
  - Startup continues even if the directory cannot be changed.
- Side effects:
  - Current shell directory may change to the current user's home after a user switch.
- Manual verification:
  - Switch to another user from a path under the previous user's home and confirm `pwd` is the new user's home after shell startup.

### `pyenv` initialization (conditional)
- Expected behavior:
  - Initializes `pyenv` only when `pyenv` is on `PATH` and `$PYENV_ROOT` is safe for the current user.
  - Skips initialization when `$PYENV_ROOT` or `$PYENV_ROOT/shims` exists but is not writable, or when `$PYENV_ROOT` points into another user's `/Users/<user>` or `/home/<user>` tree.
- Output pattern:
  - No project-specific stable output; delegated to upstream `pyenv` when initialized.
- Exit behavior:
  - Startup continues when `pyenv` is missing or skipped.
- Side effects:
  - When initialized, `$PYENV_ROOT/bin` and `$PYENV_ROOT/shims` are prepended to `PATH`.
  - When skipped, another user's shims are not prepended and no rehash is attempted.
- Manual verification:
  - Source `shell/rc/init.sh` as a different user with inherited `PYENV_ROOT` pointing at the previous user's pyenv and confirm there is no `pyenv: cannot rehash` error.

### Directory-based Colima storage on macOS

- Interactive Bash and Zsh select storage on startup and directory changes. Each terminal exports its own `COLIMA_HOME`, `LIMA_HOME` (`$COLIMA_HOME/_lima`), `COLIMA_PROFILE` and `DOCKER_HOST` (`unix://$COLIMA_HOME/$COLIMA_PROFILE/docker.sock`). The shell clears inherited `DOCKER_CONTEXT` so Docker, Compose and child processes such as `pnpm dev:setup` use that socket.
- The default is profile `default` under `/Volumes/External/colima`. Set `SHELLRC_COLIMA_EXTERNAL_VOLUME` before startup for a differently named mount point. The `colima` wrapper refuses to run without the exact mount, even if its directory exists. Docker stays pointed at the external socket while the SSD is absent.
- Approved trees share profile `local` under `$HOME/.colima` on internal storage. Its VM, images, containers and volumes are separate from the external instance. Directory changes neither start nor stop VMs and never switch the global Docker context. Running both VMs still requires distinct published host ports.
- Keep the `shell/rc/init.sh` source line in `~/.zshrc` and remove the old Colima exports and wrapper. New terminals load selection before the first prompt check.

#### `colima-local`

- `allow [directory]` and `revoke [directory]` default to the current directory and refresh this shell immediately. Approvals persist as one physical path per line in `~/.config/shellrc/colima-local`. Paths containing newlines are unsupported. Matching includes descendants, excludes similarly named siblings and follows symlinks to their targets. Revocation removes the exact entry. An approved ancestor still covers its descendants.
- `list` prints each approval once. `start` requires an approved directory and starts the internal Docker VM without activating a global context. `status` prints the selected environment, profile, socket and prompt health (`healthy`, `unavailable` or `unknown`). `--help` prints usage.
- Successful operations return zero. Invalid syntax returns 2, unavailable or unknown health returns 1, and startup propagates the Colima exit status.
- To check manually, run `cd ~/Workspace/judgmatic`, `colima-local allow`, `colima-local start`, then `cd judgmatic-platform && docker ps`. Compare `colima-local status` with a second terminal outside the approved tree. Run `colima-local revoke ~/Workspace/judgmatic` to remove that approval.

### Colima Docker health icon
- Expected behavior:
  - Bash and Zsh launch a detached background Docker check during initialization. Startup and prompt rendering never wait for the probe.
  - A detached worker checks the selected Colima profile directory (default profile on unmanaged shells), then requires an exact `OK` from Docker's `/_ping` within one second. A failure ends the check immediately.
  - After a successful ping, the worker requests the running container list with a three-second timeout. It probes each supported published PostgreSQL, Redis/Valkey, or LocalStack endpoint once using the same protocol checks as `colima-fix`. An empty list passes. Docker requests use the profile's Unix socket and bypass proxies.
  - The first completed result appears after the username as a green (healthy) or red (failed) dot, or a gray question mark if a required probe tool is missing. Later prompts start at most one worker every five seconds. A red dot stays visible through refreshes and clears on a successful check. Subsequent healthy or unknown results are hidden.
  - Storage changes invalidate the old result. Startup and prompt rendering never wait for the worker or redraw an idle prompt.
- Output pattern:
  - The segment is `[<username>]-[<icon>]-[<time>]` when visible and `[<username>]-[<time>]` when hidden.
  - Existing prompt colors, hooks, command-failure marker, and cat icon remain available.
- Side effects:
  - Maintains atomic results in a private directory under local `/tmp`, removed at shell exit.
- Manual verification:
  - Open Bash/Zsh with a disposable missing `COLIMA_HOME`. Press Enter twice after the worker finishes and confirm both prompts show red. Switch to a healthy fixture, allow the background check to finish, and confirm the warning clears.

### Zsh prompt fitting

The prompt keeps higher-priority segments when space is limited. On each redraw it probes a tool version at most once and stops requesting lower-priority segments when they no longer fit. If only one or two columns remain, the standard npm CLI is skipped because its `[]-` delimiters cannot fit. Custom npm commands and prompt truncation escapes retain the normal version and width checks. Visible versions still reflect the active project and environment.

## 4) User-Facing Function Contracts

### `clip`
- Expected behavior:
  - Read stdin and write it to the first available clipboard backend.
  - Backend priority: `pbcopy`, `wl-copy`, `xclip`, `xsel`, `clip.exe`.
- Stdout pattern:
  - No stdout required.
- Stderr pattern:
  - On missing backend: contains `install pbcopy/wl-copy/xclip/xsel`.
- Exit behavior:
  - `0` on success.
  - non-zero on backend-unavailable error.
- Side effects:
  - System clipboard contents are replaced.
- Manual verification:
  - `printf 'hello\n' | clip` then paste and confirm `hello`.

### `lsclip`
- Expected behavior:
  - In a git repo, build a compact tree of tracked files (with ignore rules) and copy it to clipboard.
  - Supports `-n|--max-depth N` and optional directory argument.
- Stdout pattern:
  - On success: `copied <N> lines, <M> bytes to clipboard`.
  - On help: `Usage: lsclip [-n N|--max-depth N] [DIR]`.
- Stderr pattern:
  - `unknown arg: <arg>`, `no such directory: <path>`, or `not a git repo` for relevant failures.
- Exit behavior:
  - `0` success.
  - `2` argument parsing errors.
  - `1` runtime/context errors.
- Side effects:
  - Clipboard write.
- Manual verification:
  - `lsclip -h`
  - `lsclip` from a git repo.

### `lscatclip`
- Expected behavior:
  - Collect files by git mode (`--git`/`--diff`) or glob mode (`--in`/`--glob`), apply excludes (`--out`), optional content filter (`--includes`), then copy concatenated file blocks to clipboard.
  - In `--diff` mode, select files from `git diff --name-only main` plus untracked files, and append `git diff --no-color main` output at the end.
  - Optional tree prelude via `--tree`.
  - `--dry` prints would-copy counts instead of writing to the clipboard.
- Stdout pattern:
  - On success: `copied <N> lines, <M> bytes to clipboard`.
  - With `--dry`: `would copy <N> lines, <M> bytes to clipboard`.
  - Output payload in clipboard includes section markers:
    - `=== <cwd> ===`
    - `----- <relative-file> -----`
    - `=== GIT DIFF: main ===` (for `--diff`)
  - On help: starts with `Usage: lscatclip`.
- Stderr pattern:
  - Argument errors: `missing pattern for --glob`, `missing CSV for --in`, `missing CSV for --out`, `missing CSV for --includes`, `unknown arg: <arg>`.
  - Context/filter errors: `no such directory: <path>`, `not a git repo`, `no main branch`, `no files matched`.
  - Optional warning: `warning: <N> lines exceed <limit> (max <M>)`.
- Exit behavior:
  - `0` success.
  - `2` argument parsing errors.
  - `1` runtime/context/no-match errors.
- Side effects:
  - Clipboard write.
  - No clipboard write with `--dry`.
- Manual verification:
  - `lscatclip -h`
  - `lscatclip --git --in '*.sh'`
  - `lscatclip --diff --in '*.sh'`
  - `lscatclip --tree --glob '*.md'`
  - `lscatclip --dry --glob '*.md'`

### `lstype`
- Expected behavior:
  - Recursively rank file extensions by total lines (default) or bytes.
  - Supports limit with `-n|--limit`.
- Stdout pattern:
  - Header lines:
    - `# top <N|all> file types by <lines|bytes>`
    - `# total <lines|bytes>: <number>`
    - `count<TAB>type`
  - Data lines: `<count><TAB>.<ext>` or `<count><TAB>[noext]`.
  - Help starts with `Usage: lstype`.
- Stderr pattern:
  - `missing value for --limit`, `limit must be an integer >= 0`, `unknown arg: <arg>`, `no such directory: <path>`, `python is required for lstype`, `no files found`.
- Exit behavior:
  - `0` success.
  - `2` argument parsing/validation errors.
  - `1` runtime/context/no-file errors.
- Side effects:
  - None expected.
- Manual verification:
  - `lstype -h`
  - `lstype --bytes --limit 5`

### `gh` (wrapper)
- Expected behavior:
  - Delegate commands to upstream `gh` unchanged by default.
  - For `gh workflow run ... -w`, remove the custom `-w` flag, dispatch the workflow, extract the new run ID from the returned Actions URL, then run `gh run watch <run-id>` until completion.
  - Forward `-R|--repo` from the dispatch command to `gh run watch`.
- Output pattern:
  - Mirrors upstream output for the workflow dispatch followed by `gh run watch` progress.
- Exit behavior:
  - Without `-w`, mirrors upstream `gh`.
  - With `-w`, returns the dispatch failure status, returns `1` when the new run ID cannot be determined, or mirrors `gh run watch` after a successful dispatch.
- Side effects:
  - Same as upstream `gh workflow run`: creates a remote workflow run.
  - With `-w`, performs read-only polling until that run completes.
- Manual verification:
  - Run `gh workflow run <workflow> -R <owner/repo> -w` and confirm it dispatches the workflow and immediately watches the returned run until completion.

### `git` (wrapper)
- Expected behavior:
  - Invoke `git` with `--no-pager` by default.
  - For stash push flows (`git stash`, `git stash -...`, `git stash push`, `git stash save`), include `--include-untracked` by default.
  - For `git push -f` and `git push --force`, include `--no-verify` and replace the force flag with `--force-with-lease` before delegating to upstream `git`.
  - `git cdx apply <worktree-id>` uses the current repo top-level directory name as the project name, creates `/tmp/<worktree-id>.patch` from `$HOME/.codex/worktrees/<worktree-id>/<project-name>` with `git diff --binary` plus untracked-file patches, then applies it to the current repo with `git apply --3way`.
  - `git cdx apply` rejects missing/extra arguments, worktree IDs containing characters outside `[A-Za-z0-9_-]`, non-git current directories, and missing or non-git Codex worktree project directories.
  - `git cdx list [-v|--verbose]` lists only worktrees belonging to the current repository that have staged, unstaged, or untracked changes; clean worktrees are omitted.
  - `git branch --pr` lists every local branch, preserving `*` for the current branch and `+` for branches checked out in other worktrees, and annotates branches whose head names match same-repository open pull requests.
  - `git branch --clean --stale [days]` reviews local branches oldest tip first. It checks the live origin default branch and same-repository GitHub PRs, including PRs for a differently named origin upstream. It skips the default branch, checked-out branches and branches with an open PR. A tip reachable from the default branch or exactly matching a closed or merged PR is offered at any age. Other tips are offered once their last commit is at least `days` old (default 30, use 0 to review all ages). Each prompt shows the branch, tip, commit date and reason. Yes deletes that local branch only, Enter skips, and EOF ends review. If the live default commit is missing locally, fetch origin before retrying.
  - `git branch --clean [<pattern>]` finds same-repository merged pull requests whose head names match local branches and verifies the corresponding branch is absent from the live `origin` remote. When an optional Git ref glob is provided, local branches matching it are also eligible even when they still exist on `origin`. It skips all eligible branches checked out in any worktree and asks for confirmation before force-deleting the rest.
  - `git lc` counts added and removed lines in the current staged changes; when there are no staged changes, it counts all uncommitted tracked changes plus untracked text file lines. `git lc -v [branch]` also prints current per-file counts, branch diff counts against `origin/main` by default (or `origin/<branch>`/`<branch>` when provided), and a branch-plus-current total.
  - `git yolo` finds the newest author/committer identity in local commit history whose name contains `malai`, runs `git add .` only when there are no staged changes, amends with that identity when found, and when `-f` or `--force` is passed amends with `--no-verify` before pushing with `--no-verify --force-with-lease`.
  - After successful `git commit` commands, print the resulting `HEAD` author account.
  - After successful `git checkout` commands that switch away from a named branch, set `previousBranch` to the branch name from before the checkout.
  - `git ri [branch]` defaults `branch` to `main`; it fetches the selected branch from `origin`, checks out the local branch, fast-forwards it to `origin/<branch>`, checks out the original branch, sets `previousBranch` to the selected branch, then starts `git rebase -i <branch>`.
  - Delegate all other subcommands to upstream `git`.
- Output pattern:
  - Mirrors upstream `git` for the delegated command.
  - `git lc` prints one line as green `+<added>` then red `-<removed>`, for example `+4 -12`. `git lc -v [branch]` prints `current`, `branch (<ref>)`, and `branch + current` sections. Per-file rows are `+<added> -<removed> <path>`, and each section ends with or contains a `+<added> -<removed> total` row.
  - `git yolo` mirrors upstream output for the add command when it runs, the amend commit command, plus the `--no-verify --force-with-lease` push command when `-f` or `--force` is passed; the forced amend commit runs with `--no-verify`.
  - `git ri` mirrors upstream output for fetch, checkout, fast-forward merge, and interactive rebase commands against the selected base branch.
  - `git cdx list` prints each dirty worktree as a colored `<path>  <short-head> [<branch>]` or `<path>  <short-head> (detached HEAD)` header, followed by colored file-extension counts sorted by count and a total change count.
  - `git cdx list -v` and `git cdx list --verbose` replace the extension summary with colored `git status --short` rows.
  - In `git branch --pr`, ordinary branches use standard-style `<marker> <branch>` rows while open-PR branches use colored `<marker> #<pr-number> <branch> <pr-url>` rows. The candidate list from `git branch --clean` prints colored `#<pr-number> <branch> <pr-url>` rows for PR branches, plain branch-name rows for additional pattern matches, and prompts `Force-delete <N> local branch(es)? [y/N]` before deletion.
  - On successful commit, prints `Commiter identity: <name> <email>` using the resulting `HEAD` author, with `<name>` colored using the same 256-color code as the prompt username.
- Exit behavior:
  - Mirrors upstream `git` for the delegated command.
  - `git cdx apply` and `git cdx list` return `2` for usage/argument validation errors and `1` for invalid repo/worktree context checks before delegation.
  - `git branch --pr` and `git branch --clean` return non-zero when outside a Git repository, when `gh` is unavailable, or when their Git/GitHub queries fail.
  - `git yolo` stops at the first failing command and returns that non-zero exit status.
- Side effects:
  - Same as upstream `git` for the delegated command.
  - `git checkout` may update the current shell variable `previousBranch` after a successful branch switch.
  - `git ri` updates local refs from `origin`, may fast-forward the selected local base branch, and may rewrite the original branch through interactive rebase.
  - `git stash` default behavior includes untracked files in created stashes.
  - `git cdx apply <worktree-id>` writes `/tmp/<worktree-id>.patch` and may change the current working tree through `git apply --3way`.
  - `git cdx list` has no intended side effects.
  - `git branch --pr` has no intended side effects. After explicit confirmation, `git branch --clean` force-deletes only the displayed eligible local branches; pattern-matched branches may still have a corresponding branch on `origin`. It does not delete remote branches and does not delete a branch checked out in any worktree.
  - `git lc` has no intended side effects.
  - `git yolo` stages all working tree changes under the current directory only when there are no staged changes; when staged changes already exist, it amends only those staged changes and leaves other working tree changes unstaged. It may set the amended commit author/committer from local `malai` history, amends the current commit without editing the message, and when `-f` or `--force` is passed amends with `--no-verify` before pushing with `--no-verify --force-with-lease` to the configured upstream.
- Manual verification:
  - `type git` (or `typeset -f git`) and confirm wrapper includes `--no-pager`.
  - In a disposable git repo with `main` and `feature` branches, run `git checkout main` from `feature` and confirm `echo "$previousBranch"` prints `feature`; then run `git checkout "$previousBranch"` and confirm the current branch is `feature` and `previousBranch` is `main`.
  - In a disposable git repo where `origin/main` is ahead of local `main`, run `GIT_SEQUENCE_EDITOR=true git ri` from `feature` and confirm local `main` equals `origin/main`, current branch is still `feature`, `previousBranch` is `main`, and `git merge-base feature main` equals `main`.
  - In a disposable git repo where `origin/dev` is ahead of local `dev`, run `GIT_SEQUENCE_EDITOR=true git ri dev` from `feature` and confirm local `dev` equals `origin/dev`, current branch is still `feature`, `previousBranch` is `dev`, and `git merge-base feature dev` equals `dev`.
  - In a git repo with tracked + untracked changes, run `git stash -m "check"` and confirm untracked files are removed from working tree and present in `git stash show --name-only --include-untracked stash@{0}`.
  - From outside a git repo, run `git cdx apply c5de` and confirm it is refused. From a project repo with `$HOME/.codex/worktrees/c5de/<project-name>` containing a compatible diff and an untracked file, run `git cdx apply c5de` and confirm `/tmp/c5de.patch` is written and the patch is applied with `--3way`, including the untracked file.
  - In a repo with clean and dirty linked worktrees, run `git cdx list` from any linked worktree and confirm only dirty worktrees appear with colored extension summaries; run `git cdx list -v` and confirm the summaries are replaced by colored short status rows.
  - In a repository with local branches for open and merged same-repository PRs, run `git branch --pr` and confirm every local branch appears, with matching open PRs rendered as colored PR rows and current/linked-worktree markers preserved. Delete one merged PR's remote head, run `git branch --clean`, decline once and confirm no branch is deleted, then confirm and verify only that local branch is deleted; verify merged branches still on `origin` and branches checked out in linked worktrees remain. Create local `backup/local-only`, `backup/still-remote`, and `other/keep` branches, push `backup/still-remote`, then run `git branch --clean 'backup/*'`; verify the two `backup/*` branches and normal eligible PR branches are offered together, confirmation deletes their local refs, `other/keep` remains, and the remote `backup/still-remote` ref remains.
  - In a git repo with a branch ahead of `origin/main`, unstaged tracked changes, and an untracked text file, run `git lc` and `git lc -v` and confirm current, branch, and branch-plus-current totals; then stage the tracked file, run `git lc` and `git lc -v`, and confirm only staged changes are included in the current and branch-plus-current totals. Run `git lc -v dev` and confirm the branch section uses `origin/dev` when it exists.
  - In a disposable git repo with a temporary local bare remote, change a tracked file, run `git yolo`, and confirm only the local branch points to the amended commit; stage one tracked file while leaving another tracked file unstaged, run `git yolo`, and confirm only the staged file is amended; then install failing pre-commit and pre-push hooks, run `git yolo -f`, and confirm the local and remote branch point to the amended commit.
  - In a disposable git repo with a stale remote-tracking branch, run `git push -f` and `git push --force` and confirm they do not overwrite the remote branch; then refresh the remote-tracking branch, install a failing pre-push hook, run `git push -f`, and confirm the push succeeds.

### `gdc`
- Expected behavior:
  - Fetch `origin` quietly.
  - Diff from `origin` default branch ref to `HEAD`.
  - Copy diff output to clipboard.
- Stdout pattern:
  - `Copied git diff: <changed> lines (+<added> / -<removed>)`.
- Stderr pattern:
  - Clipboard backend errors may surface from `clip`.
- Exit behavior:
  - `0` success.
  - non-zero if clipboard write fails (or git operation fails before copy).
- Side effects:
  - Network read via `git fetch`.
  - Clipboard write.
- Manual verification:
  - `gdc` in a git repo with local diff vs remote default branch.

### `dots_diag`
- Expected behavior:
  - Print runtime shell config diagnostics.
- Stdout pattern:
  - Contains:
    - `DOTS_ROOT=<path>`
    - `DOTS_OS=<mac|linux|other>`
    - `shell=<zsh|bash>`
  - May also contain `clip=<path>` when `clip` resolves.
- Exit behavior:
  - `0` expected.
- Side effects:
  - None.
- Manual verification:
  - `dots_diag`

### `nvm` (conditional)
- Expected behavior:
  - During startup, prepends the newest installed `$NVM_DIR/versions/node/v*/bin` directory to `PATH` without sourcing NVM.
  - The `nvm` command is available only if `$NVM_DIR/nvm.sh` exists.
  - First `nvm` call lazy-loads NVM without auto-selecting a Node version, then delegates arguments to real `nvm`.
- Output pattern:
  - No project-specific stable output; delegated to upstream `nvm`.
- Exit behavior:
  - Shell startup continues if no installed NVM Node version exists.
  - Mirrors upstream `nvm` behavior after lazy-load.
- Side effects:
  - Does not source NVM during startup.
  - Prepends the selected installed NVM Node version to `PATH` when available.
  - Loads NVM functions into the current shell session on first `nvm` call.
- Manual verification:
  - `type nvm` and `nvm --version` (when installed).
  - In a clean shell, source `shell/rc/init.sh`, run `command -v node`, and confirm it points at the newest installed `$NVM_DIR/versions/node/v*/bin/node`.
  - Run `nvm current` and confirm the lazy-loaded NVM reports that selected version.

### `sdk` (conditional)
- Expected behavior:
  - Available only if `$SDKMAN_DIR/bin/sdkman-init.sh` exists.
  - First call lazy-loads SDKMAN and delegates to real `sdk`.
- Output pattern:
  - No project-specific stable output; delegated to upstream SDKMAN.
- Exit behavior:
  - Mirrors upstream `sdk` behavior after load.
- Side effects:
  - Loads SDKMAN functions into current shell session.
- Manual verification:
  - `type sdk` and `sdk version` (when installed).

## 5) Alias Contracts

| Alias | Expected behavior | Output pattern | Exit behavior | Side effects | Manual verification |
| --- | --- | --- | --- | --- | --- |
| `ls` | Colorized `ls` variant based on platform/tools. | Underlying `ls` output, color enabled when supported. | Mirrors underlying `ls`. | None. | `alias ls`; `ls` |
| `vi` | Runs `vim`. | Mirrors `vim`. | Mirrors `vim`. | Opens editor. | `alias vi`; `vi --version` |
| `oc` | Runs `opencommit`. | Mirrors `opencommit`. | Mirrors `opencommit`. | Depends on tool. | `alias oc`; `type opencommit` |
| `grep` | Runs `grep` with excluded dirs (`__pycache__`, `node_modules`, `.git`). | Mirrors `grep` results minus excluded dirs. | Mirrors `grep`. | None. | `alias grep` |
| `bb` | Shutdown shortcut (`sudo shutdown -h now` on macOS, `shutdown 0` otherwise). | No stable output guaranteed. | Mirrors underlying shutdown command. | Host shutdown/halt. | `alias bb` (do not execute casually) |
| `bbr` | Restart shortcut (`sudo shutdown -r now` on macOS, `shutdown -r 0` otherwise). | No stable output guaranteed. | Mirrors underlying shutdown command. | Host restart. | `alias bbr` (do not execute casually) |
| `python` | Maps to `python3`. | Mirrors `python3`. | Mirrors `python3`. | None. | `alias python`; `python --version` |
| `pip` | Maps to `pip3`. | Mirrors `pip3`. | Mirrors `pip3`. | Package management side effects depend on command. | `alias pip`; `pip --version` |
| `colima-autoheal` (macOS) | Manages automatic recovery of the external default VM. | Agent state, health, recovery result or logs. | See script contract. | Installs a user LaunchAgent and may restart the external VM on reconnect. | Run `colima-autoheal --help` and `colima-autoheal status`. |
| `colima-fix` | Runs `shell/colima-fix.sh` for the selected profile or the requested override. | Progress and Colima diagnostics. | Mirrors recovery result. | Stops and starts the targeted VM. | Run `colima-fix --help` and exercise recovery with stub tools. |
| `nmr` | On Linux, restart NetworkManager. On macOS, flush DNS caches, restart `mDNSResponder`, and set `Wi-Fi` DNS servers to `1.1.1.1` and `8.8.8.8`. | No stable output guaranteed. | Mirrors underlying commands. | Network interruption/restart; on macOS also updates Wi-Fi DNS servers. | `alias nmr` |
| `webunblocker` (Linux) | Remove `/etc/hosts`, then run `nmr`. | No stable output guaranteed. | Mirrors underlying commands. | Deletes `/etc/hosts`, restarts network. | `alias webunblocker` |

## 6) Repo Script Contracts

### `shell/colima-autoheal.sh` (macOS)

- `enable` installs or refreshes `~/Library/LaunchAgents/local.shellrc.colima-autoheal.plist` in the user's GUI session. Setup records the checkout path, physical Colima home and external volume UUID. The job runs at login, on mounts and every 30 seconds, independently of interactive shells. Use the standard Homebrew paths for Colima, Lima, Docker and jq.
- Xcode Command Line Tools build and locally sign `Colima Autoheal.app` from `desktop/macos/colima-autoheal.m`. The app launches only the checkout's `check` command so macOS can request Removable Volumes access for that job. A denied configuration file open is logged and reported by `status` until a background check regains access.
- Installation requires an existing default Docker VM. The agent checks that the writable external device holds `default/colima.yaml`, `_lima/colima/lima.yaml`, `_lima/colima/diffdisk` and `_lima/_disks/colima/datadisk`. Missing, internal, replaced or incomplete storage prevents recovery. No Colima home or VM disk is initialized. The pinned home also applies inside local projects.
- A successful Docker ping and a numeric Lima host-agent PID establish that the VM ran during this boot. The agent recognizes a reconnect by observing the home disappear and return, or by seeing a new device node for the same volume. A clean stop removes the PID file. A missing or changed PID, reboot or stale PID without a previous successful ping cannot trigger recovery.
- On reconnect with the same PID, the agent uses the Docker and published-service checks below. Two failures five seconds apart allow one `colima-fix` attempt. The PID file can survive a dead VM process. Recovery relies on Colima's stop and force-stop and the existing scoped SSH cleanup. It checks the external attachment again before each step and leaves global Docker context selection alone.
- Manual and scheduled checks share a nonblocking file lock. The agent consumes the reconnect before attempting recovery, including when a repair fails or is interrupted. A new qualifying disconnect within five minutes defers recovery until the cooldown expires. An ordinary outage on a continuously attached drive never triggers a restart.
- `status` reports the LaunchAgent state, last attempt and live health without repairing. `check` evaluates the same rules as the agent and reports health even when disabled. `logs` prints up to 100 recent lines. `disable` unloads and removes the agent and helper app and clears the running observation, retaining the last result and log under `~/Library/Application Support/local.shellrc.colima-autoheal/`. It leaves both VMs alone.
- Successful actions and a cleanly stopped profile return 0. Bad syntax returns 2, a busy lock 75, missing probe tools 127, and unavailable storage, failed health or a deferred repair 1. Recovery propagates the repair command's exit status.
- For manual verification, use a disposable home and stub storage and Colima commands. Run `enable`, inspect the plist with `plutil -lint`, simulate a missing drive and a broken socket on return, and run `check` twice. Verify one stop/force-stop/start sequence, the outcome in `status` and `logs`, and plist removal on `disable`. Repeat with a healthy socket and with a clean stop to verify zero restarts.

### `shell/colima-fix.sh`
- Expected behavior:
  - With no arguments, recovers the directory-selected instance on macOS. `--local` or `--external` selects that instance for this invocation only. A standalone custom Colima home and unmanaged shells retain default-profile recovery. `--help` prints usage.
  - Requires `colima`, `curl`, `jq`, `nc` (with `-w` timeout support), `ps`, and a readable `colima.yaml` in the targeted profile directory. Rechecks storage before each recovery step and refuses unavailable storage without creating directories.
  - Runs `colima --profile <profile> stop`, force-stop, SSH cleanup, then start. Managed recovery disables context activation and config writes. Stop failures are reported and recovery continues unless the targeted host agent is still running.
  - Before startup, `shell/colima-health.sh` sends TERM only to current-user SSH masters whose full process title matches the target's `_lima/colima/ssh.sock [mux]` or `_lima/colima-local/ssh.sock [mux]`, respectively for external or internal storage. It rechecks identity before signaling, waits up to five seconds for all matching masters to exit, and refuses startup if cleanup fails. No control socket is required, and no new master is started before old masters finish exiting.
  - Ignores `COLIMA_PROFILE`. Preserves upstream diagnostics; after startup, requires a successful Docker `GET /_ping` response with body `OK`, using the profile socket with five attempts, a one-second timeout per attempt, and one-second retry delays. Local socket probes bypass HTTP proxies.
  - Reads running containers from Docker `GET /containers/json` (three-second timeout), then verifies published TCP ports by container port: PostgreSQL 5432 via SSL negotiation (`S`/`N`), Valkey/Redis 6379 via PING (`PONG` or an authentication-required response), and LocalStack 4566 via HTTP 200 JSON containing `services` at `/_localstack/health`. Host ports are discovered, including remapped ports such as 15432 and 16379. Wildcard bindings are checked through loopback. Each service gets five attempts with one-second socket timeouts and retry delays; an accepting-but-silent tunnel fails.
  - Reports when no supported published services are running. Other protocols and unpublished services are not checked. Protocol responses establish forwarding, not authenticated database queries, Prisma connectivity, or individual LocalStack service readiness.
  - Ctrl+C cancels remaining recovery steps. Does not delete data, edit configuration, or repair disks.
- Output pattern:
  - Help begins `Usage: colima-fix [--local|--external|--help]`.
  - Progress begins `colima-fix:` and successful recovery identifies the recovered profile and reports `Docker is responding`.
  - Failures identify unsupported arguments, missing commands, unavailable configuration/storage, stop failures, incomplete SSH cleanup, failed Docker health check, port-discovery errors, or unresponsive supported service forwards.
- Exit behavior:
  - `0` for help or verified recovery; `2` for unsupported arguments; `127` for missing dependencies.
  - Returns the startup command's failure status, or `1` for unavailable storage, incomplete SSH cleanup, unhealthy Docker, or failed service verification. Cancellation returns `130` (INT) or `143` (TERM).
- Side effects:
  - Stops and restarts the targeted VM, interrupting its running workloads, and terminates matching leftover SSH masters after shutdown. Colima recreates its normal forwards during startup using the existing configuration.
- Manual verification:
  - Run `shell/colima-fix.sh --help`. With temporary `colima`, `curl` and `ps` stubs, verify that bare recovery and both overrides use the expected profile, socket and SSH masters. Check stop failures, cleanup and startup failures, request bytes, service responses, retries and rejection of silent peers. A live recovery interrupts the targeted VM.

### `tests/run.sh`
- Expected behavior:
  - Run the suite for `bash` and `zsh` when installed.
  - Uses isolated temp home/bin and stubs external clipboard/network commands.
- Stdout pattern:
  - `running <shell> ... ok|fail`
  - or `skip <shell> (not installed)` if unavailable.
- Exit behavior:
  - `0` when all executed shell suites pass.
  - `1` when any executed shell suite fails.
- Side effects:
  - Creates and removes temporary files/dirs under temp path.
- Manual verification:
  - `./tests/run.sh`

### `tests/suite.sh`
- Expected behavior:
  - Runs named tests via `tests_suite_main`.
  - Requires `DOTS_REPO_ROOT` and `SHELLRC_TEST_CLIP_OUTPUT` in environment.
- Stdout pattern:
  - Per-test lines: `  [pass/fail marker] <test name>`
  - Summary: `<shell>: <N> run, <M> failed`.
- Stderr pattern:
  - If required env is missing: `missing DOTS_REPO_ROOT or SHELLRC_TEST_CLIP_OUTPUT`.
- Exit behavior:
  - `0` when failed count is `0`.
  - `1` otherwise.
- Side effects:
  - Writes to configured clip output fixture path.
- Manual verification:
  - Usually via `./tests/run.sh` (direct invocation is harness-oriented).

### `shell/shared-sync.sh`
- Expected behavior:
  - Copy files from `shared/` to `$HOME`, preserving relative paths.
  - Includes the managed Vim configuration and bundled theme files; skips identical files, replaces differing managed copies, and preserves unrelated destination files.
  - Installs the portable Vorssaint profile at `$HOME/.config/vorssaint/settings.plist` for the next normal app launch.
  - Installs the shared `agent-md-refactor` skill from `shared/.agents/skills/agent-md-refactor/` into `$HOME/.agents/skills/agent-md-refactor/`. Its upstream revision and license are included; the skill loads on demand rather than being embedded in the shared `AGENTS.md`.
  - Installs `shared/.codex/AGENTS.md` and `shared/.codex/instructions/*.md` together under `$HOME/.codex/`. The root guide routes agents to task-specific instructions; relative links resolve from the containing guide's directory in both source and installed copies.
  - Installs `shared/.claude/CLAUDE.md` at `$HOME/.claude/CLAUDE.md` so Claude Code imports the same global guide. The repository-root `CLAUDE.md` imports this repository's `AGENTS.md`.
  - `--quiet` suppresses informational stderr messages.
- Output pattern:
  - Non-quiet mode may emit:
    - `shared-sync: <rel> -> <dest>`
    - `shared-sync: cannot create <dir>`
    - `shared-sync: failed to copy <src> -> <dest>`
- Exit behavior:
  - Expected `0` in normal operation paths (including no-op when prerequisites are missing).
- Side effects:
  - Writes/updates files under `$HOME`.
- Manual verification:
  - `shell/shared-sync.sh --quiet`

### macOS reading and terminal text size

- On macOS 26, `desktop/macos/font-size.swift` sets the current user's 14 pt reading preset and preserves individual app overrides. It resizes every saved Apple Terminal profile and both the normal and non-ASCII fonts in each locally stored iTerm2 profile.
- The command validates profile formats before writing and only saves preferences that differ. An iTerm2 custom preferences location raises an error because it takes precedence over the local profile store.
- Manual verification uses `desktop/macos/font-size.swift --check`. It reports the target and profile counts, exits 0 when the preferences match, and exits 1 on differences or errors. Both commands run entirely from the terminal.

### macOS centered row shortcuts

- When Vorssaint is installed, macOS shell initialization builds the two Command Bar script entry points from the same native helper. An up-to-date installation skips the build. Ctrl+Option+I and Ctrl+Option+K use the centered half-width portion of the top and bottom rows on the focused window’s display. Shift selects the built-in center sixths.

### Plasma 6 window tiling

- A local KDE Plasma 6 interactive shell checks the window layout. After a successful, unchanged install check, subsequent shells verify checksums of the setup code, source profile, installed script and metadata, and saved state. A change or missing checksum falls back to `python3 desktop/plasma6/setup.py auto`. A fresh install loads the script into the running KWin session so its shortcuts work immediately. An unchanged completed install and a paused profile do no desktop writes. Other desktops and SSH sessions skip setup.
- Setup installs a per-user KWin script under the XDG data directory, enables drag-to-edge snapping and maps the portable Vorssaint layout keys to KDE. The focused window uses its output's usable geometry. Ctrl+Alt+Shift+I places the window in the top-center sixth and Ctrl+Alt+Shift+K in the bottom-center sixth. Without Shift, I and K place a half-width, half-height window at the center of the same row. Restore walks back through recent placements per window.
- Shortcut conflicts are recorded in the XDG state directory before removing the occupied chord. Other bindings on the same action, including multi-key sequences, keep their values. Interrupted installs can be retried.
- `undo` disables the script, returns managed edge options and displaced chords when they have not been reassigned, and pauses future automatic installs. `apply` resumes setup. Successful setup is quiet. Errors and skipped restores identify the affected operation on stderr.

### Personal Toshy and Konsole settings

- On KDE, explicitly including `desktop/plasma6/toshy-layouts.py` from Toshy's `user_apps` slice registers the active Control+Alt KWin layout shortcuts for the local GUI and terminal keyboard mappings. Each placement calls KWin's registered action over the session bus. The include also adds the physical PC logo-key + Space alias for KRunner and Command+1 through Command+9 for Konsole tabs. See the [installation instructions](README.md#personal-shortcuts-on-a-fresh-mac-style-arch-installation) for the optional device override and service reload.
- A Konsole profile with `SHELLRC_TAHOE_PROMPT=1` makes the Zsh prompt use its terminal palette. The marker becomes the current TTY so nested Zsh on that TTY retains the colors. Other tabs need their own profile marker.
- Manual verification uses the shortcut table and Linux desktop check in the README. The automated suite exercises installation, rollback, undo and layout geometry without an active desktop.

## 7) Internal Loaded Helpers (No Stable User Output Contract)
The following are implementation helpers, not direct user contracts:
- `_shellrc_should_ignore`, `_shellrc_find_prune_set`, `_shellrc_render_tree`, `_clip_cmd`
- `_dots_tmpdir`, `_dots_autoupdate_run`, `_dots_autoupdate_start`
- `_shellrc_source_env_file`, `_shellrc_auto_env`
- `_shellrc_current_user`, `_shellrc_user_home`, `_shellrc_path_home_user`, `_shellrc_home_for_current_user`, `_shellrc_cd_home_if_foreign_pwd`, `_shellrc_pyenv_root_is_safe`
- `_shellrc_lan_ip`, `_shellrc_prompt_username`, `_shellrc_prompt_user_hex`, `_shellrc_prompt_color_codes`, `_ip_mask`, `_git_branch`, `_venv_seg`, `_git_seg`, `_py_seg`, `_node_seg`, `_npm_seg`, `_ip_seg`, `__visible_len`, `_build_prompt`, `precmd`
- `_shellrc_colima_cleanup`, `_shellrc_colima_worker`, `_shellrc_colima_update`, `_shellrc_colima_prompt_tick`
- `_shellrc_colima_approved`, `_shellrc_colima_select`, `_shellrc_colima_require_mount`, `_shellrc_colima_edit`, `_shellrc_colima_before_command`
- `_shellrc_restore_keys`, `_load_glob`, `_load_funcs`

Agents should not assert stable output contracts for these helpers unless they are intentionally promoted to user-facing commands.

## 8) Current Observed Gaps (Traceability)
- Observation date: May 13, 2026.
- No current observed gaps after `./tests/run.sh` passes in bash and zsh.

## 9) Source Traceability
Contracts in this document are grounded in:
- `shell/functions/clip_backend.sh`
- `shell/functions/lsclip.sh`
- `shell/functions/lscatclip.sh`
- `shell/functions/lstype.sh`
- `shell/functions/gdc.sh`
- `desktop/macos/colima-autoheal.m`
- `shell/colima-autoheal.sh`
- `shell/colima-fix.sh`
- `shell/colima-health.sh`
- `shell/colima-storage.sh`
- `shell/rc/01-user-context.sh`
- `shell/rc/05-pyenv.sh`
- `shell/rc/12-safety-keys.sh`
- `shell/rc/20-aliases.sh`
- `shell/rc/30-directory-history.sh`
- `shell/rc/45-colima.sh`
- `shell/rc/50-prompt.sh`
- `shell/rc/90-os-linux.sh`
- `shell/rc/init.sh`
- `tests/run.sh`
- `tests/suite.sh`
- `shell/shared-sync.sh`
- `shared/.vimrc`
- `shared/.vim/colors/gruvbox.vim`
- `shared/.vim/autoload/gruvbox.vim`
- `shared/.vim/gruvbox-source.txt`

## 10) Agent Specification Maintenance Rules
- If an agent believes behavior may have changed from this specification (or is ambiguous), the agent must explicitly notify the user and request user verification/check before finalizing claims about expected behavior.
- For any user-requested functionality change (adding, refactoring, or removing behavior), updating `SPECIFICATIONS.md` in the same change is mandatory.
- "Spec updated" means the affected command/alias/script contract sections are revised to reflect the new expected user-facing behavior and output patterns.
- This update requirement is always-on and has no optional path for behavior changes requested by the user.
