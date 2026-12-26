# Trama

A terminal written in Blood 0.0.24 (pinned in `package.blood`). Read `README.md` for what each file
does.

- Before finishing: `blood test`, `blood check`, `blood lint`, then
  `blood build --release trama.main -o trama.exe` and use the window. Tests do not cover drawing or
  real shells.
- Rules about tabs, groups and panes go in `workspace.blood`, positions in `layout.blood`. Both stay
  free of drawing, clocks and shells so tests can call them directly.
- Calls to `ui.terminal` and `pty` stay in `main.blood`, `shell.blood` and `draw_panes`, because
  Blood changes often and that is where an upgrade hurts.
- Output from a program must never read the clipboard, open a link or run a command. Only a key or
  a click may.
- Warp's code is AGPL. Ideas are fine; do not copy or translate its source.
- `ui.desktop` cannot be used: Blood 0.0.24 refuses it as an outside package on Windows.
