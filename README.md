# Kronidas

A light terminal with vertical and horizontal tabs, tab groups and split panes, written in
[Blood](https://blood-lang.org/).

*Kronidas* is a Greek name for Zeus, "son of Cronus". Say it KRO-ni-das, like Leonidas.

![Kronidas with grouped tabs, split panes, command blocks and the state of each program](docs/kronidas.png)

> **Status: early.** It runs on Windows x64 and on Linux x86-64, under X11 and Wayland. Linux has only
> been tried on Ubuntu 24.04 in a container without a graphics card. The Blood code compiles for macOS,
> but nobody has linked or run it there yet. The Windows x64 package has not been tested on Windows 11
> on ARM under emulation.
>
> Windows ARM64 is not available yet: there is no `kronidas-windows-arm64.zip` release. The native
> ARM64 build is currently blocked in Blood, which passes `-fno-gnu-inline-asm` to the C code of
> external packages, while on ARM64 `<windows.h>` includes Clang's `intrin.h`; it fails in Blood's `ui`
> package at `win/d3d12_win.c` (still in Blood 0.0.30/dev). See
> [waner11/kronidas#97](https://github.com/waner11/kronidas/issues/97) and
> [anomalyco/blood#214](https://github.com/anomalyco/blood/issues/214) /
> [#11273](https://github.com/anomalyco/blood/issues/11273).

## What it does

- Tabs in a sidebar or along the top; switch at any time.
- Named, colored groups that fold. Drag tabs and whole groups to rearrange them.
- Split panes in both directions, with dividers you can drag.
- The place to type stays at the bottom of the pane from the start, with earlier commands above.
  When your prompt does not show the folder, a line above it does.
- Several shells: PowerShell 7, Windows PowerShell, Command Prompt, Git Bash and WSL on Windows;
  your login shell and any of zsh, bash, fish and sh elsewhere.
- Command blocks: each command is grouped with its output, and a red edge marks the ones that
  failed. Click one, or jump between them with the keyboard, and copy the command, its output or both.
- A command palette: type part of an action's name and run it.
- A search box for your tabs and groups: type part of a name, a folder or a shell and go there.
  It also finds files under the folder of the pane. It finds your Claude Code and Codex sessions too,
  by title, folder or anything said in them, and resumes one in a new tab. It is always in view at the
  top, and you can narrow it to one kind.
- A mark on each tab whose program says that it works, waits for you, is done or failed, as Claude
  Code and Codex do. Neither has been seen doing so on Linux yet.
- One shortcut goes to the next agent that needs you, in any tab.
- A new task gets its own branch, folder and tab, so you can work on several things in one repository
  at once. Kronidas runs git, and can start Claude Code or Codex there with what you want done.
- A tab in a git worktree shows a branch icon and the branch. Closing the last tab of a task asks what
  to do with its folder.
- On Windows, the taskbar button flashes when an agent needs you while you use another program.
- New tabs and panes open in the folder you are in. WSL, and plain sh outside Linux, do not report it.
- Your tabs, groups, panes, folders, text size and layout come back when you reopen it. Each shell
  starts when you first look at its tab, so remembered tabs cost next to nothing.
- 10,000 lines of history per pane, plus search, links, copy and paste
  from Blood's terminal packages.
- Colors, font, shell and shortcuts in one text file that applies as you save it.

There is no settings screen.

## How light

With one PowerShell tab open on Windows, next to Warp on the same laptop:

| | Kronidas | Warp |
|---|---:|---:|
| Memory | **95 MB** | 423 MB |
| CPU while idle, of one core | **0.39 %** | 0.93 % |
| Size on disk | **6.5 MB** | 400 MB |
| Time until the shell starts | **121 ms** | 875 ms |

[All the numbers](docs/benchmarks.md), how they were taken and how to repeat them.

## Try it

On Windows, paste this in PowerShell and press Enter:

```powershell
irm https://raw.githubusercontent.com/waner11/kronidas/main/install.ps1 | iex
```

On Linux, in a terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/waner11/kronidas/main/install.sh | sh
```

Each takes the latest release and checks its sum, which shows that the file is the one that was
published, not who made it: Kronidas is not signed. It installs for you alone, without administrator
rights, and the same line later brings the newest version. On Ubuntu and Debian, it shows the `apt-get`
line for the packages that Kronidas needs and runs it with `sudo` only after you say yes. Where Scoop
already has Kronidas, the Windows line stops and tells you to use `scoop update kronidas`. You can read
[install.ps1](install.ps1) and [install.sh](install.sh) before you run them.

To uninstall on Windows:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/waner11/kronidas/main/install.ps1))) -Uninstall
```

To uninstall on Linux:

```sh
curl -fsSL https://raw.githubusercontent.com/waner11/kronidas/main/install.sh | sh -s -- --uninstall
```

Your settings and your session, `settings.toml` and `session.json`, stay.

You can also download the [latest release](https://github.com/waner11/kronidas/releases/latest): take
`kronidas-windows-x64.zip` or `kronidas-linux-x64.tar.gz` from *Assets*. `kronidas-windows-arm64.zip`
is not published yet; see [waner11/kronidas#97](https://github.com/waner11/kronidas/issues/97). Its page
says what has changed since the one before.

On Windows you can also install it with [Scoop](https://scoop.sh), which puts it in the Start menu and in
`PATH`, and needs git for the first line:

```powershell
scoop bucket add kronidas https://github.com/waner11/kronidas
scoop install kronidas/kronidas
```

`scoop update kronidas` then brings each new release, with Kronidas closed.

- Windows x64: unpack the package and start `kronidas.exe`. It is not signed, so Windows may warn the
  first time: choose **More info**, then **Run anyway**. Smart App Control in Windows 11, where it is
  on, can block it with no such choice. Keep the other files beside it. `vcruntime140.dll` is Microsoft's
  Visual C++ runtime, which Kronidas needs to start, and is under [Microsoft's own terms](THIRD_PARTY.md).
  `conpty.dll` and `OpenConsole.exe` are Microsoft's newer console. Without them long output is slower,
  Shift+Enter in Claude Code sends the message instead of adding a line, and Claude Code does not report
  its state to Kronidas, though Codex still does. The Windows ARM64 package is not published yet; see
  [waner11/kronidas#97](https://github.com/waner11/kronidas/issues/97).
- Linux: it is built on Ubuntu 24.04 and needs a system about as new, a monospaced font and a Vulkan
  driver (`mesa-vulkan-drivers` on Ubuntu). Keep `libwgpu_native.so` beside `kronidas`.

This page describes the latest code, which can have more than the latest release. To try what is not in the
release yet, open the latest green run of
[Build](https://github.com/waner11/kronidas/actions/workflows/build.yml?query=branch%3Amain+is%3Asuccess)
and take the same files from *Artifacts*. GitHub asks you to sign in for that and keeps them for 90 days.

### Check a download

`SHA256SUMS.txt`, beside the packages in the same release or Build run, has the SHA-256 sum of each. It
tells you whether what you downloaded is the file that was published, and does not take the warning of
Windows away. Put it in the folder of your download, which can be one package or more, and check there.

On Windows, in PowerShell, this prints the line of the package, or nothing if the file is not the same:

```powershell
Select-String (Get-FileHash kronidas-windows-x64.zip).Hash SHA256SUMS.txt
```

There is no `kronidas-windows-arm64.zip` yet; see [waner11/kronidas#97](https://github.com/waner11/kronidas/issues/97).

On Linux, this says `OK` beside the name of each package that is there:

```sh
sha256sum -c --ignore-missing SHA256SUMS.txt
```

## Use

| Action | Windows and Linux | macOS |
|---|---|---|
| Find and run an action | Ctrl+Shift+P | Cmd+P |
| Find tabs, groups and files | Ctrl+Shift+S | Cmd+S |
| New tab / close pane | Ctrl+Shift+T / Ctrl+Shift+W | Cmd+T / Cmd+W |
| New task, in a worktree of its own | Ctrl+Shift+N | Cmd+N |
| Split right / down | Ctrl+Shift+D / Ctrl+Shift+E | Cmd+D / Cmd+Shift+D |
| Move between panes | Alt+arrows | Cmd+Option+arrows |
| Next / previous tab | Ctrl+Tab / Ctrl+Shift+Tab | the same |
| Go to tab 1 to 9 | Ctrl+1 to Ctrl+9 | Cmd+1 to Cmd+9 |
| Go to the next agent that needs you | Ctrl+Shift+A | Cmd+Shift+A |
| Put the tab in a new group | Ctrl+Shift+G | Cmd+G |
| Rename the tab | Ctrl+Shift+R | Cmd+R |
| Sidebar or top bar | Ctrl+Shift+B | Cmd+B |
| Previous / next command | Ctrl+Shift+Up / Ctrl+Shift+Down | Cmd+Up / Cmd+Down |
| Copy the output of the selected or last command | Ctrl+Shift+O | Cmd+O |
| Copy / paste / find | Ctrl+Shift+C / V / F | Cmd+C / V / F |
| Paste, on Windows | Ctrl+V too | |
| Text size | Ctrl and + - 0 | Cmd and + - 0 |
| Open the settings | Ctrl+Shift+, | Cmd+, |

The first one opens the command palette, which lists the other actions in this table with the
shortcuts they have now. Type part of a name, move with the arrows and press Enter, or click one.
Escape closes it.

The second one searches your tabs and groups. Type parts of a tab's name, its group's name, or the
folder or shell of any of its panes. Every word must match, in any order. Choosing a tab goes to it,
and to the pane that has those words. Choosing a group goes to its first tab. A folded group opens.
A click on the box that says *Search* opens it as well. It is under the buttons of the sidebar, or
beside them in the top bar, where a narrow window leaves only its icon.

Once you type, it also lists files under the folder of the pane you are in, after the tabs and
groups. Choosing one writes its path where you are typing, with the quotes needed by the shell the
pane was opened with, and does not press Enter, which is handy for giving a file to an AI agent. What
`.gitignore` leaves out does not show, unless the pane is in a folder that is itself left out. It stops
at 200 files; type more to narrow it. It finds no files in WSL, in a shell Kronidas does not know, or in
a network folder without a drive letter, such as `\\server\share`.

Under the text of the search, *All*, *Tabs*, *Files* and *Sessions* choose what it looks for. Click
one, or go through them with Tab and Shift+Tab while you type. What you typed stays, and *Tabs* lists
groups too. The search opens with *All* every time.

The search also lists your Claude Code and Codex sessions together, newest first, up to 1,000, by
title and folder, and each row says which agent it is from. Choosing one opens a new tab in its
folder with your usual shell and starts the agent there with `--resume` or `resume` and the id of the
session. As for [a new task](#starting-with-claude-code-or-codex), that is the file that Kronidas found,
by its whole path, so an alias or a function called `claude` or `codex` does not count. If Kronidas
already resumed the session and it still runs, it goes to that tab. One you started by hand, or from
another Kronidas window, is opened again in a new tab. One whose folder is gone, or on Windows is on the
network, is not resumed, nor is any when your shell goes to another folder as it starts. A session is
not resumed either when Kronidas does not find the agent, when your usual shell is WSL, whose Linux
cannot use the agent of Windows, or when the path cannot be typed safely in your usual shell, which is
one Kronidas does not know or fish on Windows. The same goes for an agent that is a `.cmd` with a sign in
its path that also keeps [a new task](#starting-with-claude-code-or-codex) from starting.
No tab opens then. A notice says why. In `sh` and shells Kronidas does not know, a session counts as running
until its shell ends. Sessions of Codex's subagents and archived ones are not listed. A Claude Code
conversation that you brought into Codex shows twice, once for each agent, because each can go on with its
own copy.

With three letters or more, a moment after you stop typing, the search also looks in the
conversations of the sessions it lists, newest first. Every word has to be in the conversation, in any
message. Sessions found this way come after everything else, with the line that matched in place of
the folder. While it looks, the count says `searching…`, and a box with no row yet says what it is
looking for. Only what you and the agent wrote counts, not the output of tools or what is attached.
Claude Code keeps what you type while it is still working as an attachment, so that is not found
either. Only *All* and *Sessions* do this. It starts over when you change the text, and stops when you
close the box or choose something.

When you open the search, Kronidas reads the start and the end of the newest Claude Code session files
in `~/.claude/projects`, or in `projects` in the folder `CLAUDE_CONFIG_DIR` names, for each title and
folder and, without a title, the last message. Of Codex, it reads its list of names,
`session_index.jsonl`, and the start of the newest session files in `~/.codex/sessions`, packed ones
too, for each title and folder and, without a name, the first message. When `CODEX_HOME` names a
folder, Kronidas looks there instead of in `~/.codex`. Looking for words in conversations reads more:
the files of the listed sessions that the title and folder leave out, in pieces and, if need be, to
the end, again each time it looks. Kronidas keeps no index of them and writes nothing of what was said to
disk. It stops reading sessions while only tabs or files are searched, and files are looked for only
with *All* or *Files*. All of it stays on this computer: Kronidas sends none of it and writes no title or
id to any file. Your shell can keep the command, with the id, in its own history. In a shell that
Kronidas knows, other than fish on Windows, that command names a variable of its tab, so from a tab
opened without an agent it does not resume the session. The new tab's folder is remembered like that of
any tab. Neither agent's session files are a public format, so a new version of one can leave its
sessions out of the list.

The mark on a tab is a blue ring while its program works, two amber bars while it waits for you, a
green disc when it is done and a red exclamation mark when it failed. In the sidebar, the second line
of the tab says it in words and, if the program says which, that it needs permission, has a question
or needs you to sign in. A tab with several panes, like a folded group, shows the most pressing state:
waiting, then failed, then done, then working. The mark for done goes once you have had the pane on
screen in the window you are using; the others stay while the program reports them. When the shell
shows a new prompt, what a program that ended was doing goes away, and what it finished or failed
stays until you look. Only what a program reports counts, with an open protocol,
[OSC 7501](https://www.superlogical.com/rex/docs/build/program-status). Kronidas does not guess, so a
program that reports nothing has no mark. In shells that do not mark their commands, such as WSL,
`sh` and shells reached over SSH, the state of a program that was killed stays until another report or
the end of the shell.

Ctrl+Shift+A, or Cmd+Shift+A on macOS, goes to the next pane whose program needs you, in any tab:
first those that wait for you, then those that failed, then those that are done and you have not seen.
Press it again for the next one; after the last it starts over, and only then comes back to one you
left without an answer. It opens the group if it is folded and types nothing in the pane. When none
needs you, it does nothing.

On Windows, the taskbar button and the title bar of Kronidas flash when a program starts to wait for you,
fails or finishes while you use another program. They go on until you come back to the window, which never
comes to the front by itself, and there is no sound. A program that reports the same state again does not
ask again. `agent_attention = false` in the settings turns this off. On Linux and macOS nothing flashes,
because Blood gives no way to ask for attention there.

The button beside **+** makes a new group with a new tab in it; type its name and press Enter. Rest
the pointer on a button to see what it does. The gear beside the buttons at the top opens the
settings. Right-click a tab or a group for everything else, and right-click **+** to pick a shell,
make a group or open the settings. Right-click a command to copy parts of it. With a command selected
and no text selected, Copy takes the command and its output; Escape lets go of it.

On Windows, Ctrl+V pastes as well as Ctrl+Shift+V. With a picture copied and no text, either one
attaches it in Claude Code, which takes pictures with Alt+V there: Kronidas sends that key when
Claude Code reports its state or, where no report arrives, when the pane's title starts with its
mark. With `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` set it does neither, so press Alt+V yourself. In any
other program, Ctrl+V goes to the program when there is no text to paste.

In the name of a tab or a group while you type it, in the search box and in the command palette, Ctrl+V
(Cmd+V on macOS) and your shortcut for Paste both paste, whatever else the settings give Ctrl+V to. Line
breaks and tabs become spaces there, so a paste never accepts a name or runs anything, and a very long
text is cut. *Task*, in the box of a new task, takes a longer paste, up to 20,000 bytes, which is above
what is sent to an agent, so a task that was cut is never sent.

Several lines go in at once where the program can tell a paste from typing, as Claude Code and bash
can. In PowerShell and Command Prompt every line would run, so Kronidas asks first.

A program that handles the mouse, such as Claude Code in fullscreen, also gets a sideways swipe on a
touchpad or a tilt of the wheel. Shift and the wheel do the same there: up is left and down is right.
What moves then is up to the program, and dragging with Shift still selects text. In any other
program, moving sideways does nothing. On Linux, Blood does not pass on the swipe or the tilt, so only
Shift and the wheel work.

`kronidas FOLDER` adds a tab in that folder. `KRONIDAS_SHELL` names the shell to start first,
ahead of the one in the settings.

## New tasks

Ctrl+Shift+N (Cmd+N on macOS), or *New task* in the command palette or the **+** menu, makes a branch and
a [worktree](https://git-scm.com/docs/git-worktree) of the repository you are in, and opens a tab there
with your usual shell. *Start with* in the box says who starts there:
[Claude Code or Codex](#starting-with-claude-code-or-codex), or only the shell. With only the shell,
type a name and press Enter. That name is only for the tab, the branch and the folder: it is never typed
in the shell or run, and no agent gets it.

- The box shows the names of the branch and the folder before you press Enter. Tab goes from field to
  field, and you can change both names. Kronidas adds a number to a name that is taken, also when only a
  remote has a branch with it. It adds none to a name you changed yourself: the box says when a branch or
  folder on this computer has it.
- *Start from* has the current branch, or the one in the `task_branch` setting when the repository has
  it. With neither, as on a detached `HEAD`, you choose one. Type to find another, and choose it with
  the arrows and Enter or a click. The branches of this computer come first, then those known only from
  a remote, such as `origin/development`. The setting needs that whole name too.
- Kronidas does not fetch or pull, so a branch can be behind the server. When that matters, update it
  first: with `git pull` while you are on it, or with `git fetch` for one known only from a remote.
- The folder is `<repository>-worktrees/<name>`, beside the repository. The tab joins the group of the
  tab you were in. If that one is in no group, both go to the group named after the repository, which is
  made if there is none.
- The new folder has what is in the commit it starts from and nothing else. It lacks your changes without
  a commit, and the files git ignores, such as `.env` or `node_modules`: copy or install what you need.
- Escape closes the box while git works, and the tab opens when it is ready. If you close Kronidas
  before that, the task is not made.
- When git fails, what the task had made is removed, and Kronidas tells you what it could not remove.
  The branch of a task stays until you remove it with `git branch -d`. Its folder stays until you delete
  it when you [close its tab](#closing-a-task), or with `git worktree remove`.
- The hooks of the repository run, as when you use git yourself. When a `post-checkout` hook leaves a
  program running, send its output to a file or to `/dev/null`: nothing reads it once git ends, and the
  program can fail when it writes.
- It needs git 2.31 or newer. It does not work in WSL, or in a network folder without a drive letter. It
  was not tried on a network drive that has one.

### Starting with Claude Code or Codex

*Start with* lists the agents that Kronidas finds in `PATH` and in `~/.local/bin`, and on Linux and macOS
also in `/opt/homebrew/bin` and `/usr/local/bin`. That is the `PATH` Kronidas was started with: a folder
that only a start-up file of your shell adds, as nvm does, does not count when you open Kronidas from the
desktop, neither here nor when a session is resumed. On Windows an agent is an `.exe` or a `.cmd`. With
WSL as your usual shell, also through the `bash.exe` of Windows, it offers only the shell. Choose with a click,
or with the arrows or Space. Kronidas remembers the one you chose when you press Enter, also if git then
fails, and the first time it is only the shell. You can also add [other agents](#other-agents).

With an agent, the box has two more things to fill. *Task* is what you want done, and *Name* is made
from its first words, up to 40 letters, until you change it. Press Enter, and the agent starts in the
new tab with the text as its first message. With nothing written it opens and waits, and the name is
that of the agent.

- The text is one line. A line break that you paste becomes a space, and hidden characters, such as marks
  of writing direction, are left out.
- The agent gets the text with a space before it, so that a word such as `mcp` or `-v` is not taken for
  a command or an option. It goes in a variable of the new shell, `KRONIDAS_TASK`, and what Kronidas
  types only names the variable, so no shell reads the text as a command.
- Kronidas adds no option and no instruction. The agent works with your own settings and permissions.
  In a folder you have not trusted it can ask you first, and Kronidas does not answer for you.
- Kronidas starts the file it found, by its whole path, so an alias or a function called `claude` or
  `codex` does not count. On Linux and macOS, when the folder of the agent is not in `PATH`, that shell
  gets it at the end of its `PATH`, because the agent can need a program beside it.
- In fish on Windows, or a shell Kronidas does not know, that path is typed without quotes, and on
  Windows with `/`. So the agent starts only when the path has nothing but ASCII letters, digits and
  `-_./:=`. With any other, such as one with a space, the box says why and Enter makes nothing: start
  the task from another usual shell.
- On Windows, an agent that is a `.cmd` starts only when its path has no sign that Windows would read there:
  `!` in Command Prompt, two `%` in any other shell, and in one that is not PowerShell either, such as Git
  Bash, also `&` or `^`, or, when the path has no plain space, one of `(),;=` or another blank, such as the
  wide space of Japanese. The box says why here too, and Enter makes nothing: from Git Bash, Windows
  could otherwise run a file of the repository in place of the agent.
- An agent can be a script that looks in `PATH` for the program that runs it, such as `node`. A relative
  folder there, such as `bin` or `.`, is read from the folder of the new tab, so a repository can have a
  `node` of its own started, and that program gets the text of the task. To avoid it, have only whole
  paths in `PATH`, also in what the start-up files of your shell add. This holds for the
  [agents of the settings](#other-agents) too, and for a resumed session, where that program gets the id
  of the session. On Linux and macOS, and in Git Bash, an empty part of `PATH`, as in `:/usr/bin`, counts
  as a relative folder.
- If you type or paste in the new tab before the agent starts, it is not started. It is not started either
  when the folder is gone, when your shell goes to another folder as it starts, when it shows no prompt in 30
  seconds, or when by the time the folder is ready your usual shell is WSL or one that cannot start the agent
  by its path. A notice says why.
- Kronidas cannot see the prompt of sh or of a shell it does not know, so there it types the command at
  once.
- Kronidas does not save the text. Its first words are the name of the tab, which is saved, so a short
  task is saved whole. The text stays in `KRONIDAS_TASK` in that shell, where what you run can read it.
- An antivirus can block an agent, because it gets the task on its command line. The shell then says
  so, for example `Access is denied.`
- PowerShell 7 needs to be 7.3 or newer. An older one splits a task at each `"`, and the agent can take
  a part of it for an option.
- With an agent that is a `.cmd`, as npm installs it, or on Windows with a shell that cannot hand over a
  text, `cmd /c name` in the tab of a task or a resumed session no longer runs a program of the folder
  it is in, and needs `.\name`. It still runs one when `PATH` has `.`. Command Prompt itself is as always.

Some texts cannot reach the agent as written. Then it opens without the task, which is not kept. The box
says `Opens empty:` and why before you press Enter, and a notice says it again. That stays so when you
change your usual shell after Enter:

- For Claude Code, a text whose first word starts with `/` and has no other `/`, such as `/help`, which
  it would run as its own command. `/src/main.c is broken` is sent.
- For Claude Code, `exit`, `quit`, `:q`, `:q!`, `:wq` or `:wq!` alone, which would close it.
- A shell Kronidas cannot hand a text from safely, such as fish on Windows or one it does not know.
- A `.cmd` with Git Bash or another bash, zsh or sh on Windows.
- A `.cmd` with a text that has `"`, `%` or `!` or ends in `\`, or whose own path has a `%` or a `!` with
  which it still starts.
- A text that is too long: more than 15,000 bytes, or 7,500 in Command Prompt or for a `.cmd`. The space
  before it counts, and in Command Prompt and Windows PowerShell each `"` counts twice.

### Other agents

Add an agent in the [settings](#settings) with a name and the command that starts it:

```toml
[agents]
"OpenCode" = "opencode --prompt {task}"
"My agent" = "myagent --chat"
```

*Start with* shows them after Claude Code and Codex, by the name you gave them, up to 40 letters. With
more than three choices, an arrow on each side shows the others.

- `{task}` stands for what you write in *Task*. Put it once, alone or at the end of an option, and then
  with no `/` or `\` in that option. As with the other agents, the text goes in a variable, never in what
  Kronidas types, and the options count toward its length.
- Without `{task}` the agent opens empty, and the box says `Opens empty:` and
  `Its command in the settings has no {task}.`
- When no text is sent, no option is dropped: `--prompt {task}` gives `--prompt` an empty text, and
  `--prompt={task}` becomes `--prompt=`. A `{task}` alone that follows no option with `-` is left out.
- Spaces split the command into words. `"` or `'` keep one together. A path of Windows goes in a text
  between single quotes, as in `'"C:\My tools\agent.exe" {task}'`.
- No word can be empty, end in `\`, or have `\\`, `$`, `%`, `!`, `^`, `&`, `|`, `<`, `>`, a backtick, a `"`
  inside it, a hidden character, or a sign outside ASCII that is not a letter or a digit. When you need
  one, put the command in a script of your own.
- The program is a name, looked for in the folders above, or a whole path. On Windows that is an `.exe`,
  a `.cmd` or a `.bat`. A file that an option names, as in `python agent.py`, is looked for in the new
  folder, which has what the repository has: write its whole path.
- An agent shows even when its program is not found. The box then says so, and Enter makes nothing.
- A tab has a mark for one of these agents only if the agent reports its state with
  [OSC 7501](https://www.superlogical.com/rex/docs/build/program-status). The search does not find or
  resume the sessions of other agents.
- The options are typed in the shell, so they stay on the screen and in its history: put no keys there.
- An option gets `~` and `*` as you write them, because it is typed between quotes: write
  `--config C:/Users/me/agent.toml`, not `--config ~/agent.toml`.
- Kronidas starts the file it found, by its whole path. In fish on Windows, or a shell Kronidas does not
  know, that path and the options are typed without quotes, so an agent starts only when they and its
  program in the settings have nothing but ASCII letters, digits and `-_./:=`.
- Git Bash changes an option that starts with `/`, or has such a path after `=`, into a Windows path.
  With it, or another bash, zsh or sh on Windows, a `.cmd` in a folder with a space cannot take an option
  that is empty or has a space. A script that reads its options one by one, with `%1`, gets one with
  `=`, `,` or `;` in parts there, as when you type it. With `%*`, as npm writes them, it arrives whole.
- The limits of a `.cmd` are those of a `.bat` too.
- Only your `settings.toml` adds agents. Nothing in a repository does.

## Worktrees

A tab in a [git worktree](https://git-scm.com/docs/git-worktree) has a branch icon. In the sidebar the
name of the branch comes with it, beside the state of the program; the top bar has only the icon. This is
so for any worktree, also one made with git or with `claude --worktree`, and not for the main folder of a
repository.

- A tab with several panes shows the worktree of the focused one, or of another when that one is in none.
- When someone switches the branch, the tab follows within about a second. On a commit without a branch
  it shows the first seven digits of the commit, and `worktree` when it cannot tell, as in a repository
  that keeps its branches in a reftable.
- Kronidas reads this from the files of git, without starting git. A pane in a network folder without a
  drive letter has no icon, and one in WSL has that of the folder it started in.

The line above the prompt says `worktree on branch` and its name, or `worktree at commit` and its digits,
after the folder when the prompt does not show it. It is there only with the prompt at the bottom, and
where command blocks work and the shell reports its folder, so WSL and sh do not get it.

In a worktree that *New task* made, the line also says how many files are changed or new, as in `1 file
changed` or `no changes`. Git counts them at the first new prompt after you type or paste in the pane, so
what a program changes by itself does not move the number until then. Submodules are not counted. There
is no number when the repository's own configuration sets a `clean` or `process` filter, when it is a
partial clone, or when counting takes more than 2 seconds.

### Closing a task

Closing the last tab in a worktree that *New task* made opens a box before any shell is ended. It has the
path of the folder, what deleting it would lose, and *Delete the folder*, *Keep the folder* and *Cancel*.
Read the path: a program can report a folder that it is not in. Choose with a click, or with the arrows
or Tab and then Enter. Escape, or a click beside the box, cancels.

- Enter takes *Delete the folder* when everything is committed, and *Keep the folder* when something
  would be lost. Ignored files alone leave *Delete the folder*. Until git has looked, nothing is chosen.
- Deleting takes the folder with all that is in it: changed and new files, ignored ones such as `.env`,
  files marked `--assume-unchanged` or `--skip-worktree`, commits on no branch, other repositories inside,
  all that is only in submodules, and an unfinished merge or rebase. The box says which of these it found.
  It does not name a repository more than three folders below an ignored folder, such as one in
  `node_modules/a/b/c/d`, only the ignored folder. *Delete the folder* can then be what Enter takes.
- The branch stays, with its commits.
- A worktree that git has locked, or cannot look at, cannot be deleted from the box.
- *Delete the folder* ends the shells of the tab, and what runs in them, such as an agent. Git looks
  again before they end and once more before deleting. If the folder has changed, nothing is deleted: the
  box shows what is in it now, or, when you have closed the box, a notice says so. That is also so when a
  file it had counted was written again. A write to an ignored file does not count, and one inside
  another repository or a submodule may not.
- While git deletes, Escape closes the box and the deletion goes on. The tab closes when the folder is
  gone, and `<repository>-worktrees` goes with the last folder in it. Until then the tab cannot be split,
  and new tabs opened from it start in your home folder. If you close Kronidas, a deletion that git has
  begun is finished first, and a window you open in the meantime starts clean and is not remembered.
  Before git has begun, the folder stays.
- A shell that ends by itself in the last pane of such a tab, as with `exit`, leaves the pane open. Press
  Enter and the box opens.

When the folder cannot be deleted, a notice names it and says why. The tab stays, with its shells ended,
so you can still read it and copy from it, and closing it asks again. On Windows, a folder that a program
still uses is left as it was. On Linux and macOS Kronidas does not look for such a program, and deletes
the folder all the same.

Kronidas asks nothing when you close a group, Kronidas itself or a pane that is not the last of its tab,
or when another tab of the window is in the worktree. A tab with panes in two worktrees of tasks asks
about one, that of the focused pane first. It never offers to delete the main folder, a worktree made
otherwise, or one that a task made in an earlier version of Kronidas. Remove those with
`git worktree remove`.

## Settings

They live in `kronidas/settings.toml`, in `%APPDATA%` on Windows and in `$XDG_CONFIG_HOME` or `~/.config`
elsewhere. Open it with the gear and, if there is none, it is made for you with every setting listed
and switched off. For example:

```toml
theme = "light"               # or "dark"
font = "Consolas"             # any monospaced font you have installed
font_size = 15
shell = "Git Bash"            # a name from the + menu, or a program
prompt = "top"                # or "bottom", where it stays without this
agent_attention = false       # the taskbar button does not flash when an agent needs you
task_branch = "main"          # new tasks start here, or from the current branch where there is no such one

[colors]                      # these go over the theme
background = "#fdf6e3"
accent = "#cb4b16"

[agents]                      # more agents for new tasks
"OpenCode" = "opencode --prompt {task}"

[keys]
new_tab = ["ctrl+shift+t", "f2"]
copy = "ctrl+c"               # with nothing to copy it still stops the running program
paste = "ctrl+shift+v"        # on Windows, leaves Ctrl+V to programs such as Vim
rename_tab = []               # no shortcut
```

The light theme, with its usual colors:

![The same window with the light theme](docs/kronidas-light.png)

- Changes apply about a second after you save, except the shell, which is for new tabs.
- A setting Kronidas cannot use keeps its usual value, and a notice in the corner says which one and why.
  If the file cannot be read as TOML at all, the settings in use stay.
- An [agent](#other-agents) that Kronidas cannot use is left out, and the notice says why. The same name
  written twice makes the whole file unreadable as TOML.
- A shortcut needs Ctrl, Alt or Cmd, unless it is a function key, or Shift with a key such as Insert.
  Giving it to one action takes it from any other.
- `new_group` is the shortcut that puts the open tab in a new group. The button beside **+** opens a new
  tab instead.
- With the prompt at the bottom, a line above it shows the folder, unless the prompt already has it:
  whole, with ~ or by its last part. In a [worktree](#worktrees) the line says that too, also when the
  prompt has the folder. It needs the marks of command blocks and a shell that reports its folder, so
  WSL and sh do not get it.
- Zooming with the keyboard is added to `font_size`, and Ctrl+0 (Cmd+0) goes back to it.

## How command blocks work

The shell marks where each command starts and ends (OSC 133). Kronidas adds what is needed when it starts
PowerShell, bash, zsh, fish, Command Prompt or Git Bash, after your own start-up files and without
changing them. WSL, sh and shells reached over SSH have no blocks unless they send the marks themselves.

- What is copied is what the terminal shows, so a prompt drawn at the right of the line comes along.
- Command Prompt does not say whether a command failed.
- When an output is longer than the history, the part that is left can still be copied.

## What is remembered

One file, `kronidas/session.json`, in `%LOCALAPPDATA%` on Windows and in `$XDG_STATE_HOME` or
`~/.local/state` elsewhere. It holds tab and group names, folders, shell names, the window's look
and the agent you last chose for a [new task](#new-tasks), by its name if it is one from your
settings. It never holds what was on the screen or what you typed, other than those names, and running
programs do not come back. It does not hold the state of programs either, and nothing about worktrees:
that is read from the folders again. Delete it to start over.

In each worktree it makes, Kronidas leaves a file `kronidas` where git keeps what belongs to that
worktree alone, outside the folder you work in. It is how Kronidas knows which ones it may offer to
delete.

The `kronidas/shell` folder beside it holds the start-up files Kronidas hands to bash and zsh. It writes
them again when they are missing or changed.

The first window keeps the session. Others opened beside it start clean and are not remembered. A
file Kronidas cannot understand is kept next to it as `session.json.unreadable`.

## Build

You need [Blood 0.0.24](https://blood-lang.org/) and Clang 19 or later. On Windows, also the Visual
Studio C++ build tools.

On Linux, also `wgpu-native` v29 from its
[releases](https://github.com/gfx-rs/wgpu-native/releases) in `/usr/local` (the `include` folder, and
`lib/libwgpu_native.so` followed by `ldconfig`), a Vulkan driver, and these packages, named here as on
Ubuntu 24.04. Blood looks for Clang as `clang`.

```sh
sudo apt install clang-19 lld-19 libwayland-dev libxcb1-dev libxcb-randr0-dev libxkbcommon-dev \
  libfreetype-dev libharfbuzz-dev libfontconfig-dev mesa-vulkan-drivers
```

Then, on any system:

```sh
blood pkg fetch
blood test
blood build --release kronidas.main -o kronidas      # kronidas.exe on Windows x64
blood build --release --target aarch64-pc-windows-msvc kronidas.main -o kronidas.exe  # Windows ARM64
```

The Windows ARM64 build currently fails in Blood's `ui` package (`intrin.h` inline assembly); see
[waner11/kronidas#97](https://github.com/waner11/kronidas/issues/97).

On Windows the result works by itself where Microsoft's Visual C++ runtime is installed. If Windows asks
for `VCRUNTIME140.dll`, as it can when you copy `kronidas.exe` alone to another computer, install the
[runtime](https://aka.ms/vc14/vc_redist.x64.exe) (or `vc_redist.arm64.exe` on ARM64). To print long output
as fast as the download does, take
`runtimes/win-x64/native/conpty.dll` and `build/native/runtimes/x64/OpenConsole.exe` (or
`runtimes/win-arm64/native/conpty.dll` and `build/native/runtimes/arm64/OpenConsole.exe` for ARM64) from
[Microsoft.Windows.Console.ConPTY 1.25.261218001](https://www.nuget.org/packages/Microsoft.Windows.Console.ConPTY/1.25.261218001),
which is a zip file, and put both beside `kronidas.exe`. For ARM64, put
`vendor/conpty/arm64/conpty.lib` in place of `vendor/conpty/conpty.lib` before building.

Blood is pre-alpha and changes without notice, so `package.blood` pins the exact version.

## How it is put together

| File | Job |
|---|---|
| `src/workspace.blood` | Tabs, groups and split panes as plain data |
| `src/layout.blood` | Every rectangle: panes, dividers, the tab strip and drop targets |
| `src/hint.blood` | When the label of a button shows, and what it says |
| `src/picker.blood` | The box of the command palette and the search: what it lists, how typing narrows it and its keys |
| `src/task.blood` | The names of a new task, its branch and its folder, and the branch it starts from |
| `src/task_box.blood` | The box of a new task: who starts it, its fields, its keys and what it says |
| `src/own_agent.blood` | Reading an agent of the settings: its name and its command |
| `src/task_agent.blood` | Which agents are installed, with those of the settings, the command that starts one with a task or a session, and when a task is not sent |
| `src/git.blood` | Runs git in a thread: reads a repository, makes a worktree or undoes one, says what deleting one would lose, deletes it and counts its changed files |
| `src/worktree.blood` | Whether a folder is in a worktree, on which branch, and whether Kronidas made it |
| `src/tree_watch.blood` | The thread that reads that for the folders of the panes |
| `src/close_box.blood` | The box that asks about the folder of a worktree: what would be lost, its choices and keys |
| `src/files.blood` | Which files the search lists, and how their paths are written for each shell |
| `src/finder.blood` | The thread that looks for those files |
| `src/agent.blood` | What the sessions of any agent need: finding the newest, the folder and the words that resume one |
| `src/claude.blood` | Reading a Claude Code session |
| `src/codex.blood` | Reading a Codex session, packed or not |
| `src/talk.blood` | Looking for words in the conversation of a session |
| `src/agent_finder.blood` | The thread that reads the sessions |
| `src/talk_finder.blood` | The thread that looks in the conversations |
| `src/resume.blood` | When the command of a session or a task is typed, and when what it started is over |
| `src/status.blood` | What programs report about their state, which of it matters most, and which pane to go to next |
| `src/command.blood` | What a person can ask for |
| `src/keys.blood` | The shortcut of each action, and reading and matching them |
| `src/paste.blood` | What a paste adds to a name or to a box: one line, cut when it is very long |
| `src/settings.blood` | Reading the settings, and the file made for a new person |
| `src/shell.blood` | Finding and starting shells, having them mark their commands, and what passes between them and a pane |
| `src/blocks.blood` | Grouping each command with its output, and reading their text |
| `src/prompt.blood` | Whether a prompt waits, whether it shows the folder, and how low the rows of a pane go |
| `src/session.blood` | What is remembered, and checking it when it is read back |
| `src/store.blood` | The session and settings files, and which window may write the session |
| `src/desktop.blood` | Opening the window where a Linux desktop gives it a title bar, how far Windows scrolls for a notch of the wheel or a tilt of it, which drives are on the network, and asking for your attention |
| `src/view.blood` | Drawing |
| `src/main.blood` | The window, its input, and the loop that feeds the panes |
| `src/conpty.c` | Choosing between Microsoft's newer console and the one in Windows |
| `src/taskbar.c` | Flashing the button on the Windows taskbar |
| `src/icon.c` | The logo of the program and its window on Windows |
| `tools/icon.py` | Drawing the logo into `assets` |
| `src/console.c` | Printing the version and usage in the Windows console Kronidas was started from |

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY.md](THIRD_PARTY.md).
