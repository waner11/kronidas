# Trama and Warp, measured

Measured on December 26, 2026 with [`tools/bench.ps1`](../tools/bench.ps1). Each number is the median of
three rounds, taken in turns. This is one Windows laptop, so expect other numbers on yours; the script
is there so you can check.

| | Trama 0.1 | Warp 2026.11.18 | |
|---|---:|---:|---|
| Memory, one tab | **94 MB** | 423 MB | 4.5 times less |
| Graphics memory, one tab | **74 MB** | 286 MB | 3.9 times less |
| Memory after 60 MB of output | **107 MB** | 457 MB | 4.3 times less |
| CPU while idle, of one core | **0.36 %** | 1.06 % | 2.9 times less |
| Window created | **145 ms** | 287 ms | 2.0 times sooner |
| Shell started | **112 ms** | 885 ms | 7.9 times sooner |
| Size on disk | **4 MB** | 400 MB | about 100 times less |
| Output, plain text | 17 MB/s | **54 MB/s** | 3.1 times slower |
| Output, colored text | 16 MB/s | **55 MB/s** | 3.4 times slower |
| CPU spent on that output | 3.5 s | **2.2 s** | 1.6 times more |

Trama is much lighter. Warp is about three times faster when a program prints a lot.

## Why output is slower

In a separate run, 2.9 of the 3.7 seconds of CPU went to `conhost.exe`, the console that comes with
Windows and sits between a terminal and its shell. Trama itself used 0.9 seconds, start included. Warp
brings its own newer console, `OpenConsole.exe`, which used 0.6 seconds for the same text.

## What was compared

- Windows 11 (build 26300), Intel Core Ultra 9 275HX, 32 GB, 2560 x 1600, plugged in, Balanced power plan.
- Trama at commit `9455930`, built with `--release`. Warp v0.2026.11.18.08.17.stable_01.
- One window of 1280 x 800 pixels with one tab running PowerShell 7.7.1, in front and focused. The fonts
  differ, so Trama showed 124 x 40 characters and Warp 124 x 47.
- Trama had its usual settings. Warp was signed in, with AI features off, vertical tabs and a theme with a
  background picture. It started from a clean session, so it had no old tabs to bring back.

Warp does more than Trama, such as its AI features, its shared drive and its code editor. Part of the
difference is the cost of that.

## What each number means

- **Memory** is the private working set, the number Task Manager shows, 12 seconds after starting. It adds
  up the terminal and its helpers, console hosts included. Shells are left out.
- **Graphics memory** is dedicated plus shared, as Windows counts it for those same processes.
- **CPU** is counted in processor cycles and given as time on one core at its base speed. Idle is ten
  seconds without touching anything.
- **Window created** is when the window exists, not when it is first drawn. **Shell started** is when the
  PowerShell process begins, not when its prompt is ready.
- **Output** is how fast a program could write 30 MB of each text. It includes the Windows console, and the
  terminal may still be drawing the last of it when the clock stops.

Not measured: typing delay, scrolling smoothness, battery use, many tabs, and Linux.

## Run it

Close the terminal first, then, in PowerShell 7:

```powershell
tools/bench.ps1 trama.exe
tools/bench.ps1 "C:\Program Files\Warp\warp.exe"
```

The script opens the terminal, types one command into it and closes it, three times. The terminal has to
start with a single PowerShell 7 tab. Warp brings back earlier tabs; `-Before` takes a script block that
runs ahead of every round, where you can put its session back to a clean one. Keep a copy of yours.
