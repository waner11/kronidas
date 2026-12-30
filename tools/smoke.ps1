# Checks that Kronidas prints its version and usage in PowerShell and cmd, then opens it, types a command
# into it and closes it. Also checks that the program and its window have the logo, and that it uses the
# console and the Visual C++ runtime beside it, or the ones already in the computer when there are none.
# usage: tools/smoke.ps1 PROGRAM
param([Parameter(Mandatory)][string]$Program)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace Native -Name Window -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l); [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr w, IntPtr l); [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern uint ExtractIconEx(string file, int index, IntPtr[] large, IntPtr[] small, uint count);'
$Program = (Resolve-Path $Program).Path
$work = Join-Path ([IO.Path]::GetTempPath()) "kronidas-smoke-$PID"
New-Item -ItemType Directory $work | Out-Null
$before = $env:APPDATA, $env:LOCALAPPDATA, $env:KRONIDAS_SHELL
$kronidas = $null
$consoles = @()
# Runs in a PowerShell with a console of its own, so it can read back what Kronidas printed on the screen.
$inConsole = @'
param([string]$Program, [string]$Result)
$ErrorActionPreference = 'Stop'
$version = 'kronidas \d'
$usage = 'usage: kronidas \[FOLDER\]'
$piped = "$Result.piped"
$file = "$Result.file"
$shell = "PowerShell $($PSVersionTable.PSVersion)"
$failed = @()

function Read-Screen {
    $u = $Host.UI.RawUI
    $area = [Management.Automation.Host.Rectangle]::new(0, 0, $u.BufferSize.Width - 1, $u.CursorPosition.Y)
    $cells = $u.GetBufferContents($area)
    $rows = for ($r = 0; $r -lt $cells.GetLength(0); $r++) {
        (-join $(for ($c = 0; $c -lt $cells.GetLength(1); $c++) { $cells[$r, $c].Character })).TrimEnd()
    }
    $rows -join "`n"
}

# The shell does not wait for a window program, so the text can arrive after the command returns.
function Wait-Text([scriptblock]$Read, [string]$Pattern) {
    for ($i = 0; $i -lt 100; $i++) {
        $seen = & $Read
        if ($seen -match $Pattern) { break }
        Start-Sleep -Milliseconds 100
    }
    $seen
}

function Add-Failure([string]$Check, [string]$Seen) {
    $script:failed += "${shell}: ${Check}: got '$($Seen.Trim() -replace '\s*\n\s*', ' / ')'"
}

function Test-Screen([string]$Check, [string]$Pattern, [scriptblock]$Command) {
    Clear-Host
    & $Command
    $seen = Wait-Text { Read-Screen } $Pattern
    if ($seen -notmatch $Pattern) { Add-Failure $Check $seen }
}

function Test-File([string]$Check, [string]$Path, [scriptblock]$Command) {
    Clear-Host
    & $Command
    $text = Wait-Text { if (Test-Path $Path) { [string](Get-Content -Raw $Path) } else { '' } } $version
    $screen = Read-Screen
    if ($text -notmatch $version) { Add-Failure "$Check, in the file" $text }
    if ($screen -match $version) { Add-Failure "$Check, not on the screen" $screen }
}

try {
    Test-Screen '1 --version' $version { & $Program --version }
    Test-Screen '2 --help' $usage { & $Program --help }
    Clear-Host
    $text = [string](& $Program --version | Out-String)
    if ($text -notmatch $version) { Add-Failure '3 --version | Out-String' $text }
    Test-Screen '4 cmd --version' $version { cmd /d /c "`"$Program`" --version" }
    Test-Screen '5 cmd --help' $usage { cmd /d /c "`"$Program`" --help" }
    Test-File '6 cmd --version | more > file' $piped { cmd /d /c "`"$Program`" --version | more > `"$piped`"" }
    Test-File '7 cmd --version > file' $file { cmd /d /c "`"$Program`" --version > `"$file`"" }
} catch {
    $failed += "${shell}: $_"
}
if (!$failed) { $failed = 'ok' }
Set-Content -Path $Result -Value $failed
'@
try {
    $env:APPDATA = "$work\config"; $env:LOCALAPPDATA = "$work\state"; $env:KRONIDAS_SHELL = 'cmd.exe'
    Set-Content -Path "$work\console.ps1" -Value $inConsole
    $results = "$work\powershell.txt", "$work\pwsh.txt"
    foreach ($i in 0, 1) {
        $consoles += Start-Process ('powershell.exe', 'pwsh')[$i] -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$work\console.ps1`"", "`"$Program`"", "`"$($results[$i])`""
    }
    foreach ($p in $consoles) {
        if (!$p.WaitForExit(90000)) { $p.Kill(); throw 'the console check did not finish' }
    }
    $report = @(Get-Content $results)
    if ("$report" -ne 'ok ok') { throw "printing to a console`n$(@($report -ne 'ok') -join "`n")" }
    foreach ($case in ('--version', 0), ('--help', 0), ('-x', 2)) {
        $p = Start-Process $Program -ArgumentList $case[0] -PassThru
        $null = $p.Handle # or the exit code is lost
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw "$($case[0]) did not end" }
        if ($p.ExitCode -ne $case[1]) { throw "$($case[0]) ended with code $($p.ExitCode), expected $($case[1])" }
    }
    # Subsystem 2 is a window program, which Windows starts without a console window.
    $bytes = [IO.File]::ReadAllBytes($Program)
    $subsystem = [BitConverter]::ToUInt16($bytes, [BitConverter]::ToInt32($bytes, 0x3C) + 24 + 68)
    if ($subsystem -ne 2) { throw "expected a window program (subsystem 2), found subsystem $subsystem" }
    if ([Native.Window]::ExtractIconEx($Program, -1, $null, $null, 0) -eq 0) { throw 'the program has no icon' }
    $kronidas = Start-Process $Program -ArgumentList "`"$work`"" -PassThru -RedirectStandardError "$work\log.txt"
    $null = $kronidas.Handle # or the exit code is lost
    for ($i = 0; $i -lt 300 -and !$kronidas.HasExited -and $kronidas.MainWindowHandle -eq 0; $i++) { Start-Sleep -Milliseconds 100; $kronidas.Refresh() }
    if ($kronidas.HasExited -or $kronidas.MainWindowHandle -eq 0) { throw 'no window' }
    foreach ($size in 0, 1) { # small and big
        if ([Native.Window]::SendMessage($kronidas.MainWindowHandle, 0x7F, $size, 0) -eq 0) { throw 'the window has no icon' }
    }
    Start-Sleep 3
    foreach ($c in 'echo typed> done.txt'.ToCharArray()) { [void][Native.Window]::PostMessage($kronidas.MainWindowHandle, 0x102, [int]$c, 1); Start-Sleep -Milliseconds 20 }
    [void][Native.Window]::PostMessage($kronidas.MainWindowHandle, 0x100, 13, 0x1C0001)
    for ($i = 0; $i -lt 100 -and !(Test-Path "$work\done.txt"); $i++) { Start-Sleep -Milliseconds 100 }
    if (!(Test-Path "$work\done.txt")) { throw 'the shell did not get the command' }
    $console = if (Test-Path (Join-Path (Split-Path $Program) 'conpty.dll')) { 'OpenConsole.exe' } else { 'conhost.exe' }
    $children = (Get-CimInstance Win32_Process -Filter "ParentProcessId=$($kronidas.Id)").Name
    if ($children -notcontains $console) { throw "expected $console, found $children" }
    $runtime = Join-Path (Split-Path $Program) 'vcruntime140.dll'
    if (!(Test-Path $runtime)) { $runtime = "$env:SystemRoot\System32\vcruntime140.dll" }
    $loaded = ($kronidas.Modules | Where-Object ModuleName -eq 'vcruntime140.dll').FileName
    if ($loaded -ne $runtime) { throw "expected $runtime, loaded $loaded" }
    [void]$kronidas.CloseMainWindow()
    if (!$kronidas.WaitForExit(10000)) { throw 'it did not close' }
    if ($kronidas.ExitCode) { throw "it ended with code $($kronidas.ExitCode)" }
    "ok: the version and usage printed in PowerShell and cmd; the window opened, ran a command in $console with $runtime and closed"
} catch {
    "FAILED: $_"
    if (Test-Path "$work\log.txt") { Get-Content "$work\log.txt" }
    exit 1
} finally {
    if ($kronidas -and !$kronidas.HasExited) { $kronidas.Kill() }
    foreach ($p in $consoles) { if (!$p.HasExited) { $p.Kill() } }
    $env:APPDATA, $env:LOCALAPPDATA, $env:KRONIDAS_SHELL = $before
    Start-Sleep -Milliseconds 500 # the shell lets go of the folder
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
