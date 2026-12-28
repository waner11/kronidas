# Opens Trama, types a command into it and closes it. Also checks that it uses the console beside it, or
# the one in Windows when there is none.
# usage: tools/smoke.ps1 PROGRAM
param([Parameter(Mandatory)][string]$Program)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace Native -Name Window -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);'
$Program = (Resolve-Path $Program).Path
$work = Join-Path ([IO.Path]::GetTempPath()) "trama-smoke-$PID"
New-Item -ItemType Directory $work | Out-Null
$before = $env:APPDATA, $env:LOCALAPPDATA, $env:TRAMA_SHELL
$trama = $null
try {
    $env:APPDATA = "$work\config"; $env:LOCALAPPDATA = "$work\state"; $env:TRAMA_SHELL = 'cmd.exe'
    $trama = Start-Process $Program -ArgumentList "`"$work`"" -PassThru -RedirectStandardError "$work\log.txt"
    $null = $trama.Handle # or the exit code is lost
    for ($i = 0; $i -lt 300 -and !$trama.HasExited -and !$trama.MainWindowHandle; $i++) { Start-Sleep -Milliseconds 100; $trama.Refresh() }
    if ($trama.HasExited -or !$trama.MainWindowHandle) { throw 'no window' }
    Start-Sleep 3
    foreach ($c in 'echo typed> done.txt'.ToCharArray()) { [void][Native.Window]::PostMessage($trama.MainWindowHandle, 0x102, [int]$c, 1); Start-Sleep -Milliseconds 20 }
    [void][Native.Window]::PostMessage($trama.MainWindowHandle, 0x100, 13, 0x1C0001)
    for ($i = 0; $i -lt 100 -and !(Test-Path "$work\done.txt"); $i++) { Start-Sleep -Milliseconds 100 }
    if (!(Test-Path "$work\done.txt")) { throw 'the shell did not get the command' }
    $console = if (Test-Path (Join-Path (Split-Path $Program) 'conpty.dll')) { 'OpenConsole.exe' } else { 'conhost.exe' }
    $children = (Get-CimInstance Win32_Process -Filter "ParentProcessId=$($trama.Id)").Name
    if ($children -notcontains $console) { throw "expected $console, found $children" }
    [void]$trama.CloseMainWindow()
    if (!$trama.WaitForExit(10000)) { throw 'it did not close' }
    if ($trama.ExitCode) { throw "it ended with code $($trama.ExitCode)" }
    "ok: the window opened, ran a command in $console and closed"
} catch {
    "FAILED: $_"
    if (Test-Path "$work\log.txt") { Get-Content "$work\log.txt" }
    exit 1
} finally {
    if ($trama -and !$trama.HasExited) { $trama.Kill() }
    $env:APPDATA, $env:LOCALAPPDATA, $env:TRAMA_SHELL = $before
    Start-Sleep -Milliseconds 500 # the shell lets go of the folder
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
