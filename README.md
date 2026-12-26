# Trama

A light terminal with vertical and horizontal tabs, tab groups and split panes, written in
[Blood](https://blood-lang.org/).

*Trama* is Spanish for the weft: the threads that cross the warp to make cloth.

![Trama with grouped vertical tabs and split panes](docs/trama.png)

> **Status: 0.1, early.** It runs on Windows x64 and on Linux x86-64, under X11 and Wayland. Linux
> has only been tried on Ubuntu 24.04 in a container without a graphics card. The Blood code compiles
> for macOS, but nobody has linked or run it there yet.

## What it does

- Tabs in a sidebar or along the top; switch at any time.
- Named, colored groups that fold. Drag tabs and whole groups to rearrange them.
- Split panes in both directions, with dividers you can drag.
- Several shells: PowerShell 7, Windows PowerShell, Command Prompt, Git Bash and WSL on Windows;
  your login shell and any of zsh, bash, fish and sh elsewhere.
- New tabs and panes open in the folder you are in: with any shell on Linux, and elsewhere with
  shells that report it (PowerShell does).
- Your tabs, groups, panes, folders, text size and layout come back when you reopen it. Each shell
  starts when you first look at its tab, so remembered tabs cost next to nothing.
- 10,000 lines of history per pane, plus search, links, copy and paste
  from Blood's terminal packages.

There are no settings yet, and there are no command blocks.

## Use

| Action | Windows and Linux | macOS |
|---|---|---|
| New tab / close pane | Ctrl+Shift+T / Ctrl+Shift+W | Cmd+T / Cmd+W |
| Split right / down | Ctrl+Shift+D / Ctrl+Shift+E | Cmd+D / Cmd+Shift+D |
| Move between panes | Alt+arrows | Cmd+Option+arrows |
| Next / previous tab | Ctrl+Tab / Ctrl+Shift+Tab | the same |
| Go to tab 1 to 9 | Ctrl+1 to Ctrl+9 | Cmd+1 to Cmd+9 |
| Put the tab in a new group | Ctrl+Shift+G | Cmd+G |
| Rename the tab | Ctrl+Shift+R | Cmd+R |
| Sidebar or top bar | Ctrl+Shift+B | Cmd+B |
| Copy / paste / find | Ctrl+Shift+C / V / F | Cmd+C / V / F |
| Text size | Ctrl and + - 0 | Cmd and + - 0 |

Right-click a tab or a group for everything else, and right-click **+** to pick a shell.

`trama FOLDER` adds a tab in that folder. `TRAMA_SHELL` names the shell to start first.

## What is remembered

One file, `trama/session.json`, in `%LOCALAPPDATA%` on Windows and in `$XDG_STATE_HOME` or
`~/.local/state` elsewhere. It holds tab and group names, folders, shell names and the window's
look. It never holds what was on the screen or what you typed, and running programs do not come
back. Delete it to start over.

The first window keeps the session. Others opened beside it start clean and are not remembered. A
file Trama cannot understand is kept next to it as `session.json.unreadable`.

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
blood build --release trama.main -o trama      # trama.exe on Windows
```

Blood is pre-alpha and changes without notice, so `package.blood` pins the exact version.

## How it is put together

| File | Job |
|---|---|
| `src/workspace.blood` | Tabs, groups and split panes as plain data |
| `src/layout.blood` | Every rectangle: panes, dividers, the tab strip and drop targets |
| `src/command.blood` | What a person can ask for, and its shortcuts |
| `src/shell.blood` | Finding and starting shells |
| `src/session.blood` | What is remembered, and checking it when it is read back |
| `src/store.blood` | The session file and which window may write it |
| `src/desktop.blood` | Opening the window where a Linux desktop gives it a title bar |
| `src/view.blood` | Drawing |
| `src/main.blood` | The window, its input, and the loop that feeds the panes |

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY.md](THIRD_PARTY.md).
