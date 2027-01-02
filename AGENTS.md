# Kronidas

A terminal written in Blood 0.0.24 (pinned in `package.blood`). Read `README.md` for what each file
does.

- Before finishing: `blood test`, `blood check`, `blood lint`, then
  `blood build --release kronidas.main -o kronidas.exe` and use the window. Tests do not cover drawing or
  real shells.
- `.github/workflows/build.yml` repeats the check, tests and release build on Windows and on Linux x86-64
  and aarch64, then `tools/smoke.*` opens the packaged program and runs a command in it. It also asks each
  packaged program for its version and runs `tools/release_tests.sh`. Every run also makes `SHA256SUMS.txt`
  with the sums of the packages. The run then installs the packages with `install.ps1` and `install.sh`, and
  a release waits for that. `release.yml` calls this workflow. Lint is left out because its accepted warnings
  make it fail.
  What it downloads is in `tools/downloads.sh`: update the versions and SHA-256 sums there when Blood is
  upgraded. They stay out of `build.yml` so that finishing a version gets those of its own commit.
- A version comes out with `gh workflow run release.yml -f version=0.2.0`, from `main`, and nothing else.
  Only the owner gives that order, and it stops for anybody else: never start it without `-f try=true` unless
  they asked for that version.
  It checks the order, makes the commit with the number, runs the Build on that commit, pushes that commit to
  `main` together with its tag, publishes the release and then changes the Scoop file. It writes the number,
  so nobody changes it by hand in `package.blood` or `VERSION` of `src/main.blood`. With `-f try=true` it
  does all but push and publish, and a pull request that changes `build.yml`, `release.yml`, `tools/release*`
  or `bucket/` runs that by itself. If it stops after the tag, its job `report` says what is left, and
  `-f finish=true` with the same number ends it: it builds the commit of the tag again and skips what is
  done. It publishes with `tools/release.sh` of today's `main`, so a fix to how it publishes can go in first.
  When a newer version has come out, there is nothing to finish. The rules are in `tools/release.sh`, which
  writes to GitHub only with `PUBLISH=true`. Never set that outside the workflow or `tools/release_tests.sh`,
  which tries the rules with a made-up `gh`. The release lists the titles of the merged pull requests, so
  write them for the people who use Kronidas. No person looks at the window before people get the version:
  the smoke test runs a command in it and does not check what it draws.
- `bucket/kronidas.json` is what Scoop installs. `release.yml` changes it after each release; nobody changes
  its version, address or sum by hand. Scoop reads it from `main`.
- `install.ps1` and `install.sh` are run by people straight from `main`, so a change is live when it is
  merged and has to work with the latest published release too. They know the name of each package, its
  one top folder and `SHA256SUMS.txt`: change them together. When the Linux program needs another library,
  add its package to `install.sh`. Never run them on the computer of a person: `tools/install_tests.ps1`
  uses scratch folders and a registry key of its own, and `tools/install_tests.sh` uses containers. Both
  take the packages from `KRONIDAS_INSTALL_FROM`. Only the Build workflow runs the first one with `-Real`.
  `install.sh` takes the package of the processor, and its suite needs the packages of x86-64 and of aarch64
  in the folder. On a computer with another processor, `DOCKER_DEFAULT_PLATFORM=linux/arm64` with the
  `arm64v8/` images runs the suite emulated, in about 4 minutes.
  When Blood asks for a newer ARM processor, change `check_arm` in `install.sh` and the README.
- On Windows, `vendor/conpty/conpty.lib` puts Microsoft's newer console under Blood's `pty`, and
  `src/conpty.c` falls back to the one in Windows. To upgrade it, take the `.lib` from the same package
  as the version in `tools/downloads.sh`, and update `THIRD_PARTY.md`. Try it with and without the two files.
- The logo is drawn by `tools/icon.py`, which writes the three files in `assets`; do not edit them by hand.
  Blood refuses a `.res` in `ld_flags`, so `src/icon.c` asks the linker for it. Linux and macOS get no icon,
  because Blood has no way to set one there.
- `tools/vcruntime.ps1` puts Microsoft's Visual C++ runtime in the Windows package, from the Visual Studio
  on the runner. Never commit the file: it is not under MIT. The log of the Package step has the folder it
  came from, where `18` is Visual Studio 2026. When that number changes, read the terms of the new one
  and update `THIRD_PARTY.md`.
- Rules about tabs, groups and panes go in `workspace.blood`, positions in `layout.blood`. Both stay
  free of drawing, clocks and shells so tests can call them directly.
- Calls to `ui.terminal` and `pty` stay in `main.blood`, `shell.blood` and `draw_rows`, because
  Blood changes often and that is where an upgrade hurts. `blocks.blood` and `prompt.blood` only
  use `vt`.
- A pane that is not full draws its rows lower, and the folder line opens a gap above the prompt.
  Ask `Pane.rows()` where a row is, or which row is under the pointer. Do not multiply rows by the
  cell height, and do not tell the shell.
- Command blocks come from marks any program can print, so treat them as text: copy only when a person
  asks, and never run what a block holds. Marks from a cleared screen stay behind; `blocks` skips them.
- Shell hooks must run after the user's own start-up files and never edit those. Try each shell in the
  window after touching them: PowerShell 7, Windows PowerShell, cmd, Git Bash, bash, zsh and fish.
- Claude Code on Windows takes pictures with Alt+V and does nothing with Ctrl+V. `hand_paste` in
  `shell.blood` sends that key when `Reports` in `status.blood` knows it: by the name in its reports,
  or by the mark at the start of its title, because the console in Windows keeps the reports back. A
  title from before the newest prompt does not count. After touching that, or when its reports or marks
  change, try a picture in it with `conpty.dll` and `OpenConsole.exe` beside the program and without
  them.
- Output from a program must never read the clipboard, open a link or run a command. Only a key or
  a click may.
- Only `git.blood` runs git, in a thread and with each part as an argument of its own, never through a
  shell. When a task cannot be made it takes away what that task made and nothing else, so look at what
  git leaves behind before changing the order of its steps. Its tests use repositories in temporary
  folders.
- What a folder is comes from reading its `.git`, never from starting git: a program can report any
  folder. Besides *New task* and the question about a folder, git runs only to count changes, after a
  person typed or pasted in the pane, in a worktree with the mark of Kronidas, with `core.fsmonitor` off,
  and not where the repository sets filters or is a partial clone.
- A worktree is deleted only after a person chose it, only with the mark of Kronidas in its data folder,
  and only as it was last shown. `--force` only when the box said that files, other repositories or
  submodules would be lost. On Windows the folder is first renamed and back, because git deletes part of
  a folder in use and then forgets it.
- The text of a task goes only into `KRONIDAS_TASK`, never into what is typed, a notice, a log or
  `session.json`, except for its first words, which are the name of the tab. `task_agent.blood` says where
  it cannot be handed over. After touching its commands, or when a shell or an agent is upgraded, try
  awkward texts from each shell, and `/help` and `exit` in both agents in their interactive mode.
- The options of an agent of the settings are typed between `"`, so a sign that a shell reads there
  stays refused in `own_agent.blood`. Only `settings.toml` adds an agent, and none of its options is
  dropped. After touching its commands, try them from each shell, with an empty text too.
- An agent starts for a task only by Enter in the box, with no option added. On its own account
  Kronidas never sends a key to a running one: only what the person types or pastes reaches it.
- `session.json` is not trusted: `session.blood` checks every number and index, and shells are matched
  by name, never run from the file. Never save terminal output. Change `SESSION_VERSION` when old
  files would be misread.
- `settings.toml` belongs to the person: make it when they ask and there is none, never write to one that
  exists. A bad value keeps its usual one and adds to `problems`; it never stops Kronidas or the other
  settings. A new action needs only a line in `actions`, which also feeds the file Kronidas makes and
  the command palette.
- When trying the window, point `LOCALAPPDATA` and `APPDATA` (or `XDG_STATE_HOME` and
  `XDG_CONFIG_HOME`) at scratch folders so your own session and settings are left alone. A program
  started from a background job in Git Bash ignores Ctrl+C, and so does all it starts.
- A key that a script posts to the window on Windows gets the Ctrl and Shift that are down when the window
  reads it, and a busy window can read it late. Do not let go of them after a fixed time: wait until the
  window has answered ten `SendMessageTimeout` with `WM_NULL`, one after the other, with a pause of 20 ms
  after each answer. It answers a sent message before it reads a posted key, so ten answers without the
  pause are not enough when many keys wait. Wait the same way before pressing them. Keys of a person are
  not affected.
- GNOME draws no title bar for Wayland windows and Blood has no way to drag one, so
  `desktop.blood` sends GNOME through XWayland. Drop that once Blood draws its own.
- Warp's code is AGPL. Ideas are fine; do not copy or translate its source.
- `ui.desktop` cannot be used: Blood 0.0.24 refuses it as an outside package on Windows.
