# Kronidas and Warp, measured

Measured on December 26, 2026 with [`tools/bench.ps1`](../tools/bench.ps1). Each number is the median of
three rounds, taken in turns. This is one Windows laptop, so expect other numbers on yours; the script
is there so you can check.

The program was called Trama when it was measured.

Kronidas's three output rows and its size are from December 28, 2026, after it got
[a newer console](#why-output-got-faster). Warp was not measured again that day.

| | Kronidas 0.1 | Warp 2026.11.18 | |
|---|---:|---:|---|
| Memory, one tab | **94 MB** | 423 MB | 4.5 times less |
| Graphics memory, one tab | **74 MB** | 286 MB | 3.9 times less |
| Memory after 60 MB of output | **107 MB** | 457 MB | 4.3 times less |
| CPU while idle, of one core | **0.36 %** | 1.06 % | 2.9 times less |
| Window created | **145 ms** | 287 ms | 2.0 times sooner |
| Shell started | **112 ms** | 885 ms | 7.9 times sooner |
| Size on disk | **5 MB** | 400 MB | about 80 times less |
| Output, plain text | **89 MB/s** | 54 MB/s | 1.6 times faster |
| Output, colored text | **71 MB/s** | 55 MB/s | 1.3 times faster |
| CPU spent on that output | **0.8 s** | 2.2 s | 2.8 times less |

Kronidas is much lighter, and takes in long output faster.

## Why output got faster

On December 26 Kronidas took in 17 MB/s and spent 3.5 seconds of CPU on it. Two things held it back, and
neither was enough alone. These are single runs in a smaller window, of 72 x 26 characters:

| Plain text | Console in Windows | Microsoft's newer console |
|---|---:|---:|
| Kronidas read 64 KB, then waited 4 ms | 17.5 MB/s | 18.5 MB/s |
| Kronidas reads up to 512 KB and does not wait while more comes | 27.4 MB/s | **92 MB/s** |

A console sits between a terminal and its shell. The one that comes with Windows, `conhost.exe`, did most
of the work. Kronidas now brings the newer one Microsoft publishes for terminals, `OpenConsole.exe`, as
Warp does. Without its two files Kronidas uses the one in Windows.

The version from before, measured again on December 28 in turns with the new one, gave 17.6 MB/s and 3.4
seconds, much as it had two days earlier. Between the two, memory went from 99 to 100 MB, and from 112 to
113 MB after the output. Idle CPU was 0.55 % and 0.61 %, with rounds of the new one from 0.53 to 0.63.

## What was compared

- Windows 11 (build 26300), Intel Core Ultra 9 275HX, 32 GB, 2560 x 1600, plugged in, Balanced power plan.
- Kronidas at commit `9455930`, and for the rows of December 28 the version that brought the newer console, both
  built with `--release`. Warp v0.2026.11.18.08.17.stable_01.
- One window of 1280 x 800 pixels with one tab running PowerShell 7.7.1, in front and focused. The fonts
  differ, so Kronidas showed 124 x 40 characters and Warp 124 x 47. On December 28 the screen was at 150 %, so
  the window was 1920 x 1200, with the same 124 x 40 characters.
- Kronidas had its usual settings. Warp was signed in, with AI features off, vertical tabs and a theme with a
  background picture. It started from a clean session, so it had no old tabs to bring back.

Warp does more than Kronidas, such as its AI features, its shared drive and its code editor. Part of the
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
tools/bench.ps1 kronidas.exe
tools/bench.ps1 "C:\Program Files\Warp\warp.exe"
```

The script opens the terminal, types one command into it and closes it, three times. The terminal has to
start with a single PowerShell 7 tab. Warp brings back earlier tabs; `-Before` takes a script block that
runs ahead of every round, where you can put its session back to a clean one. Keep a copy of yours.
