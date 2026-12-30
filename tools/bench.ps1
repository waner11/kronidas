# Measures what a terminal costs on Windows: start, memory, idle CPU and a flood of output.
# usage: tools/bench.ps1 PROGRAM [-Rounds 3] [-Before { ... }] [-Json FILE]
# The terminal must start PowerShell 7 by itself. Close its other windows first. -Before runs ahead of
# every round, to put the terminal back in the same state. docs/benchmarks.md says what each number means.
param(
    [Parameter(Mandatory)][string]$Program,
    [int]$Rounds = 3,
    [scriptblock]$Before = {},
    [string]$Json,
    [int]$Settle = 8,
    [int]$Idle = 10,
    [int]$Megabytes = 30
)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace Native -Name Bench -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int w, int h, uint flags);
[DllImport("user32.dll")] public static extern short VkKeyScan(char c);
[DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint type);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll")] public static extern uint GetDpiForSystem();
[DllImport("kernel32.dll")] public static extern bool QueryProcessCycleTime(IntPtr process, out ulong cycles);
'@
[void][Native.Bench]::SetProcessDPIAware()
$scale = [Native.Bench]::GetDpiForSystem() / 96 # so the window holds as much text at any screen scale

function Send-Key([IntPtr]$Window, [int]$Key) {
    $scan = [long][Native.Bench]::MapVirtualKey($Key, 0) -shl 16
    [void][Native.Bench]::PostMessage($Window, 0x100, $Key, [IntPtr](1L -bor $scan)); Start-Sleep -Milliseconds 10
    [void][Native.Bench]::PostMessage($Window, 0x101, $Key, [IntPtr](0xC0000001L -bor $scan)); Start-Sleep -Milliseconds 10
}

# Posted keys carry no Shift, so the line may only use keys that need none.
function Send-Line([IntPtr]$Window, [string]$Text) {
    foreach ($c in $Text.ToCharArray()) {
        $key = [Native.Bench]::VkKeyScan($c)
        if ($key -shr 8) { throw "'$c' needs a modifier on this keyboard" }
        Send-Key $Window ($key -band 0xff)
    }
    Send-Key $Window 13
}

# The terminal and its helpers, console hosts included. Shells and what they start are left out.
function Get-Tree([int]$Root) {
    $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, Name, CreationDate
    $born = @{}; foreach ($p in $all) { $born[[int]$p.ProcessId] = $p.CreationDate }
    $own = @($Root); $shells = @(); $next = @($Root)
    while ($next) {
        $children = @($all | Where-Object { $next -contains $_.ParentProcessId -and $_.CreationDate -ge $born[[int]$_.ParentProcessId] })
        $shells += @($children | Where-Object Name -eq 'pwsh.exe')
        $next = @($children | Where-Object Name -ne 'pwsh.exe' | ForEach-Object { [int]$_.ProcessId })
        $own += $next
    }
    @{ Own = $own; Shells = $shells }
}

# Milliseconds of one core. Counted in cycles, because the usual process times miss work shorter than a tick.
$mhz = [Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0', '~MHz', 0)
function Get-Cpu([int[]]$Ids) {
    $sum = 0
    foreach ($p in Get-Process -Id $Ids -ErrorAction SilentlyContinue) {
        [ulong]$cycles = 0
        if (![Native.Bench]::QueryProcessCycleTime($p.Handle, [ref]$cycles)) { throw "cannot read the cycles of $($p.Name)" }
        $sum += $cycles / $mhz / 1000
    }
    $sum
}

function Get-Memory([int[]]$Ids) {
    $filter = ($Ids | ForEach-Object { "IDProcess=$_" }) -join ' OR '
    $private = (Get-CimInstance Win32_PerfRawData_PerfProc_Process -Filter $filter | Measure-Object WorkingSetPrivate -Sum).Sum
    $commit = (Get-Process -Id $Ids | Measure-Object PrivateMemorySize64 -Sum).Sum
    $gpu = 0
    foreach ($row in Get-CimInstance Win32_PerfRawData_GPUPerformanceCounters_GPUProcessMemory) {
        if ($row.Name -match '^pid_(\d+)_' -and $Ids -contains [int]$Matches[1]) { $gpu += $row.DedicatedUsage + $row.SharedUsage }
    }
    @{ Private = $private / 1MB; Commit = $commit / 1MB; Gpu = $gpu / 1MB }
}

$Program = (Resolve-Path $Program).Path
$name = [IO.Path]::GetFileNameWithoutExtension($Program)
$work = Join-Path ([IO.Path]::GetTempPath()) "kronidas-bench-$PID"
New-Item -ItemType Directory $work | Out-Null

# Two floods of the same size: plain log lines, and lines that change color at every word.
$random = [Random]::new(7)
$words = 'thread', 'weft', 'warp', 'loom', 'shuttle', 'selvage', 'heddle', 'cloth', 'yarn', 'pattern'
foreach ($kind in 'plain', 'color') {
    $text = [Text.StringBuilder]::new()
    while ($text.Length -lt 1MB) {
        for ($i = 0; $i -lt 10; $i++) {
            if ($kind -eq 'color') { [void]$text.Append("`e[38;5;$($random.Next(16, 232))m") }
            [void]$text.Append($words[$random.Next($words.Count)]).Append(' ')
        }
        if ($kind -eq 'color') { [void]$text.Append("`e[0m") }
        [void]$text.Append("`r`n")
    }
    [IO.File]::WriteAllText("$work\$kind.txt", $text.ToString())
}
@"
`$out = [Console]::OpenStandardOutput(); `$result = [ordered]@{ Columns = [Console]::WindowWidth; Rows = [Console]::WindowHeight }
foreach (`$kind in 'plain', 'color') {
    `$bytes = [IO.File]::ReadAllBytes("$work\`$kind.txt")
    `$clock = [Diagnostics.Stopwatch]::StartNew()
    for (`$n = 0; `$n -lt $Megabytes; `$n++) { for (`$at = 0; `$at -lt `$bytes.Length; `$at += 65536) { `$out.Write(`$bytes, `$at, [Math]::Min(65536, `$bytes.Length - `$at)) } }
    `$out.Flush(); `$result[`$kind] = `$bytes.Length * $Megabytes / 1MB / `$clock.Elapsed.TotalSeconds
}
`$result | ConvertTo-Json | Set-Content "$work\part.json"; Move-Item "$work\part.json" "$work\done.json"
"@ | Set-Content "$work\run.ps1"

$saved = $env:APPDATA, $env:LOCALAPPDATA
$results = @()
try {
    for ($round = 1; $round -le $Rounds; $round++) {
        if (Get-Process $name -ErrorAction SilentlyContinue | Where-Object Path -eq $Program) { throw "$name is already open" }
        & $Before
        Remove-Item "$work\done.json", "$work\config", "$work\state" -Recurse -Force -ErrorAction SilentlyContinue
        # Kronidas keeps its session and settings under these; shells keep their history there too.
        $env:APPDATA = "$work\config"; $env:LOCALAPPDATA = "$work\state"
        $terminal = Start-Process $Program -PassThru
        $env:APPDATA, $env:LOCALAPPDATA = $saved
        try {
            # Programs may show a passing window first, so the time kept is that of the one that stays.
            $handle = [IntPtr]::Zero
            while (!$terminal.HasExited -and ((Get-Date) - $terminal.StartTime).TotalSeconds -lt 4) {
                $terminal.Refresh()
                if ($terminal.MainWindowHandle -ne $handle) { $handle = $terminal.MainWindowHandle; $window = ((Get-Date) - $terminal.StartTime).TotalMilliseconds }
                Start-Sleep -Milliseconds 5
            }
            if ($terminal.HasExited -or !$handle) { throw "$name showed no window" }
            [void][Native.Bench]::SetWindowPos($handle, [IntPtr]::Zero, 40, 40, [int](1280 * $scale), [int](800 * $scale), 0x10)
            Start-Sleep $Settle

            $tree = Get-Tree $terminal.Id
            if ($tree.Shells.Count -ne 1) { throw "expected one PowerShell 7, found $($tree.Shells.Count)" }
            $shell = ($tree.Shells[0].CreationDate - $terminal.StartTime).TotalMilliseconds
            $fresh = Get-Memory $tree.Own
            $clock = [Diagnostics.Stopwatch]::StartNew(); $cpu = Get-Cpu $tree.Own
            Start-Sleep $Idle
            $idleCpu = ((Get-Cpu $tree.Own) - $cpu) / $clock.Elapsed.TotalMilliseconds * 100
            $focused = [Native.Bench]::GetForegroundWindow() -eq $handle

            $cpu = Get-Cpu $tree.Own
            Send-Line $handle ("$work\run.ps1".Substring(2).ToLowerInvariant())
            for ($i = 0; $i -lt 600 -and !(Test-Path "$work\done.json"); $i++) { Start-Sleep -Milliseconds 100 }
            if (!(Test-Path "$work\done.json")) { throw 'the output never finished' }
            Start-Sleep 3
            $flood = Get-Content "$work\done.json" | ConvertFrom-Json
            $after = Get-Memory $tree.Own
            $results += [pscustomobject][ordered]@{
                Program = $name; Round = $round
                WindowMs = [int]$window; ShellMs = [int]$shell
                PrivateMB = [int]$fresh.Private; CommitMB = [int]$fresh.Commit; GpuMB = [int]$fresh.Gpu
                IdleCpuPercent = [Math]::Round($idleCpu, 2); Focused = $focused
                PlainMBs = [Math]::Round($flood.plain, 1); ColorMBs = [Math]::Round($flood.color, 1)
                FloodCpuSeconds = [Math]::Round(((Get-Cpu $tree.Own) - $cpu) / 1000, 1)
                PrivateAfterMB = [int]$after.Private; GpuAfterMB = [int]$after.Gpu
                Processes = $tree.Own.Count; Columns = $flood.Columns; Rows = $flood.Rows
            }
            $results[-1]
        } finally {
            if (!$terminal.HasExited) { [void]$terminal.CloseMainWindow(); if (!$terminal.WaitForExit(8000)) { $terminal.Kill($true) } }
            Start-Sleep 2
        }
    }
    if ($Json) { $results | ConvertTo-Json -AsArray | Set-Content $Json }
} finally {
    $env:APPDATA, $env:LOCALAPPDATA = $saved
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
