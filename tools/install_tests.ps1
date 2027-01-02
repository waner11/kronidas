# Tries install.ps1 with the packages in FOLDER, which has kronidas-windows-x64.zip, kronidas-windows-arm64.zip and
# SHA256SUMS.txt. Each case runs it as a person does, in folders and a registry key of its own, so it changes nothing
# of who starts it.
# With -Real it uses the real folders and PATH, and so runs only in GitHub Actions.
# usage: tools/install_tests.ps1 FOLDER [-Real] [-Case NAME]
param([Parameter(Mandatory)][string]$Folder, [switch]$Real, [string]$Case = '*')
if ($Real -and $env:GITHUB_ACTIONS -ne 'true') {
    'FAILED: -Real changes the PATH and the Start menu of who starts it, so it runs only in GitHub Actions'
    exit 1
}
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$tools = {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $package = 'kronidas-windows-x64.zip'
    $inUse = 'If something is using it, close Kronidas and any console that is in that folder'
    $moveIt = '. Move that folder somewhere else and run the same line again'
    $notOurs = 'is not from this script. Move it somewhere else and run the same line again'
    $close = 'close Kronidas first, and run the same line in another console'
    $notInstalled = 'Kronidas was not installed: '
    $notUpdated = 'Kronidas was not updated, and the version that was there still works: '
    $notUninstalled = 'Kronidas was not uninstalled: '

    function Expect([string]$What, $Expected, $Got) {
        $Expected, $Got = ($Expected -join "`n"), ($Got -join "`n")
        if ($Expected -cne $Got) { throw "expected $What '$Expected', got '$Got'" }
    }

    # Who starts this can have Kronidas from Scoop, which would stop every install.
    function Remove-Shims([string]$Path) {
        @($Path.Split(';') | Where-Object { !($_.TrimEnd('\') -like '*\shims' -and (Test-Path "$_\kronidas.*")) }) -join ';'
    }

    # Without -Real: new folders with letters that no code page has together, and a key that stands for HKEY_CURRENT_USER.
    function New-Place([string]$Name, [string]$Id) {
        $c = @{ Real = $shared.Real; Id = $Id; Started = New-Object Collections.ArrayList; Runs = 0 }
        $c.Root = "$($shared.Work)\$Name $([char]0x3A9)$([char]0x4E2D)"
        $c.NoScoop = "$($c.Root)\no scoop"
        $c.Env = @{ SCOOP = ''; SCOOP_GLOBAL = $c.NoScoop; Path = Remove-Shims $env:Path; KRONIDAS_INSTALL_FROM = ''; KRONIDAS_SHELL = 'cmd.exe' }
        $null = New-Item -ItemType Directory $c.Root, $c.NoScoop
        if ($c.Real) {
            $c.Local, $c.Roaming, $c.Profile, $c.Temp = $env:LOCALAPPDATA, $env:APPDATA, $env:USERPROFILE, [IO.Path]::GetTempPath()
            $c.Key = 'Environment'
        } else {
            $c.Local, $c.Roaming, $c.Profile, $c.Temp = 'Local', 'Roaming', 'Profile', 'Temp' | ForEach-Object { "$($c.Root)\$_" }
            $null = New-Item -ItemType Directory $c.Local, "$($c.Roaming)\Microsoft\Windows\Start Menu\Programs", $c.Profile, $c.Temp
            $c.Env += @{ LOCALAPPDATA = $c.Local; APPDATA = $c.Roaming; USERPROFILE = $c.Profile; TEMP = $c.Temp; TMP = $c.Temp }
            $c.Key = "Software\KronidasTry-$Id\Environment"
            $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($c.Key)
            $key.SetValue('OTHER', '%USERPROFILE%\other', 'ExpandString')
            $key.SetValue('KRONIDAS_INSTALL', 'mine')
            $key.Close()
            [Microsoft.Win32.Registry]::SetValue("HKEY_CURRENT_USER\Software\KronidasTry-$Id", 'Mark', $Id)
            Set-PathValue $c '%USERPROFILE%\bin;C:\Tools' 'ExpandString'
        }
        $c.Folder = "$($c.Local)\Programs\Kronidas"
        $c.Record = "$($c.Folder)\installed.txt"
        $c.Shortcut = "$($c.Roaming)\Microsoft\Windows\Start Menu\Programs\Kronidas.lnk"
        $c.Before = Get-PathValue $c
        $c
    }

    function Remove-Place($c) {
        foreach ($p in $c.Started) { if (!$p.HasExited) { $p.Kill(); $null = $p.WaitForExit(5000) } }
        if (!$c.Real) { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree("Software\KronidasTry-$($c.Id)", $false) }
        for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $c.Root); $i++) { # a closed shell lets go of its folder a moment later
            try { [IO.Directory]::Delete($c.Root, $true) } catch { Start-Sleep -Milliseconds 200 }
        }
    }

    function Get-PathValue($c) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($c.Key)
        $names = @($key.GetValueNames())
        $text, $kind = $null, 'none'
        if ($names -contains 'Path') { $text, $kind = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames'), $key.GetValueKind('Path') }
        $key.Close()
        @{ Text = $text; Kind = $kind; Others = @($names | Where-Object { $_ -ne 'Path' } | Sort-Object) }
    }

    function Set-PathValue($c, $Text, [string]$Kind) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($c.Key, $true)
        if ($null -eq $Text) { $key.DeleteValue('Path', $false) } else { $key.SetValue('Path', $Text, $Kind) }
        $key.Close()
        $c.Before = Get-PathValue $c
    }

    function Expect-Path($c, $Text, [string]$Kind) {
        $now = Get-PathValue $c
        Expect 'the PATH' "$Kind [$Text]" "$($now.Kind) [$($now.Text)]"
        Expect 'the other names beside PATH' $c.Before.Others $now.Others
    }

    function Expect-PathAdded($c) {
        $kind = if ($c.Before.Kind -eq 'none') { 'ExpandString' } else { $c.Before.Kind }
        Expect-Path $c $(if ($c.Before.Text) { "$($c.Before.Text);$($c.Folder)" } else { $c.Folder }) $kind
    }

    function Expect-PathBefore($c) {
        if ($c.Before.Text) { Expect-Path $c $c.Before.Text $c.Before.Kind } else { Expect-Path $c '' 'none' }
    }

    function New-Start($c, [string]$File, [hashtable]$With = @{}) {
        $start = New-Object Diagnostics.ProcessStartInfo $File
        $start.UseShellExecute = $false
        $start.WorkingDirectory = $c.Profile
        foreach ($set in $c.Env, $With) {
            foreach ($name in $set.Keys) {
                $start.EnvironmentVariables.Remove($name)
                if ($set[$name]) { $start.EnvironmentVariables[$name] = $set[$name] }
            }
        }
        $start
    }

    # Runs Text in a PowerShell like this one. Without -Real it stops before Text if HKEY_CURRENT_USER is still the real one.
    function Start-Child($c, [string]$Text, [hashtable]$With = @{}) {
        $guard = @"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
`$null = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes('$($shared.Native)'))

"@
        if (!$c.Real) {
            $guard += @"
`$stand = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\KronidasTry-$($c.Id)', `$true)
`$null = [KronidasTry.Native]::RegOverridePredefKey([IntPtr]-2147483647, `$stand.Handle.DangerousGetHandle())
if ([Microsoft.Win32.Registry]::CurrentUser.GetValue('Mark') -cne '$($c.Id)') {
    [Console]::Error.WriteLine('the registry of the case is not in place')
    exit 97
}

"@
        }
        $start = New-Start $c $shared.Shell $With
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($guard + $Text))
        $start.Arguments = "-NoProfile -ExecutionPolicy Restricted -EncodedCommand $encoded"
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $start.RedirectStandardOutput = $start.RedirectStandardError = $true
        $start.StandardOutputEncoding = $start.StandardErrorEncoding = [Text.Encoding]::UTF8
        $p = [Diagnostics.Process]::Start($start)
        $null = $c.Started.Add($p)
        $p.StandardInput.Close()
        @{ Process = $p; Out = $p.StandardOutput.ReadToEndAsync(); Error = $p.StandardError.ReadToEndAsync() }
    }

    function Wait-Child($Child) {
        if (!$Child.Process.WaitForExit(120000)) { $Child.Process.Kill(); throw 'expected the script to end, got no end in two minutes' }
        $lines = @($Child.Out.Result -split '\r?\n' | Where-Object { $_ })
        $reason = if ($Child.Reason -and (Test-Path -LiteralPath $Child.Reason)) { (Get-Content -Raw -Encoding UTF8 -LiteralPath $Child.Reason).Trim() } else { $Child.Error.Result.Trim() }
        @{ Code = $Child.Process.ExitCode; Lines = $lines; Reason = $reason }
    }

    function Invoke-Child($c, [string]$Text, [hashtable]$With = @{}) { Wait-Child (Start-Child $c $Text $With) }

    function Start-Installer($c, [string]$From, [switch]$Uninstall, [string]$First, [string]$Address, [hashtable]$With = @{}) {
        $c.Runs++
        $reason = "$($c.Root)\reason-$($c.Runs).txt"
        $text = "Get-Content -Raw -LiteralPath '$($shared.Script)'"
        if ($Address) { $text = "($text).Replace('$($shared.Site)', '$Address')" }
        $line = if ($Uninstall) { "& ([scriptblock]::Create(($text))) -Uninstall" } else { "$text | iex" }
        $set = $With + @{ KRONIDAS_INSTALL_FROM = $From }
        $child = Start-Child $c "$First`ntry { $line } catch { Set-Content -Encoding UTF8 -LiteralPath '$reason' -Value `"`$_`"; throw }" $set
        $child.Reason = $reason
        $child
    }

    function Install($c, [string]$From, [string]$First, [string]$Address, [hashtable]$With = @{}) {
        Wait-Child (Start-Installer $c $From -First $First -Address $Address -With $With)
    }

    # Nothing answers at this address, so a download would fail.
    function Uninstall($c, [string]$First) { Wait-Child (Start-Installer $c 'http://127.0.0.1:9/v0' -Uninstall -First $First) }

    function Expect-Done($Run, [string[]]$Lines) {
        Expect 'the code' 0 "$($Run.Code)$(if ($Run.Code) { ": $($Run.Reason)" })"
        Expect 'the text' $Lines $Run.Lines
    }

    function Expect-Failure($Run, [string]$Reason) {
        Expect 'the failure' "1: $Reason" "$($Run.Code): $($Run.Reason)"
        $extra = @($Run.Lines | Where-Object { $_ -notlike 'Taking the packages from *' })
        Expect 'no other text' '' $extra
    }

    function Expect-DidNotStart($Run, [string]$Start, [string]$End) {
        if ($Run.Code -ne 1 -or !$Run.Reason.StartsWith($Start) -or !$Run.Reason.EndsWith($End)) {
            throw "expected the failure '1: $Start ... $End', got '$($Run.Code): $($Run.Reason)'"
        }
    }

    function Get-InstalledText($c, [string]$Version, [string]$From, [switch]$Update, [switch]$InPath) {
        if ($From) { "Taking the packages from $From" }
        "Kronidas $Version is installed in $($c.Folder)."
        'Start it from the Start menu, or with kronidas in a new console.'
        if ($InPath) { "It added the shortcut $($c.Shortcut)." }
        elseif (!$Update) { "It added the shortcut $($c.Shortcut) and that folder at the end of your PATH." }
        'It is not signed: Smart App Control, where it is on, can block it.'
    }

    function Get-UninstalledText($c) {
        'Kronidas is uninstalled.'
        "Your settings stay in $($c.Roaming)\kronidas\settings.toml and your session in $($c.Local)\kronidas\session.json."
    }

    function Get-PackageFiles([string]$Zip) {
        $sha = [Security.Cryptography.SHA256]::Create()
        $archive = [IO.Compression.ZipFile]::OpenRead($Zip)
        try {
            foreach ($entry in $archive.Entries | Where-Object Name) {
                $stream = $entry.Open()
                "$($entry.Name) $([BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', ''))"
                $stream.Close()
            }
        } finally { $archive.Dispose() }
    }

    function Get-Files([string]$In) {
        foreach ($file in Get-ChildItem -LiteralPath $In -Force) { "$($file.Name) $((Get-FileHash -LiteralPath $file.FullName).Hash)" }
    }

    # Everything that the script can change, with the times of the files.
    function Get-State($c) {
        foreach ($path in $c.Folder, "$($c.Folder).old", "$($c.Folder).new", $c.Shortcut) {
            if (!(Test-Path -LiteralPath $path)) { continue }
            foreach ($item in @(Get-Item -Force -LiteralPath $path) + @(if (Test-Path -LiteralPath $path -PathType Container) { Get-ChildItem -Recurse -Force -LiteralPath $path })) {
                if ($item.PSIsContainer) { "$($item.FullName)\" }
                else { "$($item.FullName) $($item.LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $item.FullName).Hash)" }
            }
        }
        $now = Get-PathValue $c
        "PATH $($now.Kind) [$($now.Text)]"
        "names $($now.Others)"
    }

    function Expect-Same($c, $Before) {
        $changes = @(Compare-Object @($Before) @(Get-State $c) -CaseSensitive | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" })
        if ($changes) { throw "expected nothing changed, got $($changes -join "`n")" }
        Expect-NoDownloads $c
    }

    function Expect-NoDownloads($c) {
        Expect 'no downloads left' '' @(Get-ChildItem -LiteralPath $c.Temp -Filter 'kronidas-*' | Where-Object { $_.Name -ne (Split-Path -Leaf $shared.Work) } | ForEach-Object Name)
    }

    function Expect-Installed($c, [string]$From, [string]$Version, [bool]$PathAdded = $true, [string]$File = $package) {
        $files = @(Get-PackageFiles "$From\$File")
        Expect 'the files of the package' @($files | Sort-Object) @(Get-Files $c.Folder | Where-Object { $_ -notlike 'installed.txt *' } | Sort-Object)
        $record = @("version $Version", "sum $((Get-FileHash -LiteralPath "$From\$File").Hash.ToLower())")
        if ($PathAdded) { $record += 'path added' }
        $lines = @(Get-Content -LiteralPath $c.Record)
        Expect 'the record' ($record + @($files | ForEach-Object { 'file ' + $_.Split(' ')[0] } | Sort-Object) + 'done') (@($lines -notlike 'file *' -ne 'done') + @($lines -like 'file *' | Sort-Object) + $lines[-1])
        foreach ($end in 'old', 'new') { Expect "a Kronidas.$end" $false (Test-Path -LiteralPath "$($c.Folder).$end") }
        $link = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($c.Shortcut)).Replace("`0", '')
        Expect 'a shortcut to the program' $true $link.Contains('%LOCALAPPDATA%\Programs\Kronidas\kronidas.exe')
        Expect-NoDownloads $c
    }

    function Expect-Gone($c) {
        foreach ($path in $c.Folder, "$($c.Folder).old", "$($c.Folder).new", $c.Shortcut) { Expect "$path to be there" $false (Test-Path -LiteralPath $path) }
    }

    # Installs the older package, where every update starts.
    function Install-Old($c) {
        $added = Get-InstalledText $c '9.9.8' $shared.OldAddress
        Expect-Done (Install $c $shared.OldAddress) $added
        Expect-Installed $c $shared.Old '9.9.8'
    }

    function Expect-Update($c, [hashtable]$With = @{}) {
        Expect-Done (Install $c $shared.NewAddress -With $With) (Get-InstalledText $c $shared.Version $shared.NewAddress -Update)
        Expect-Installed $c $shared.New $shared.Version
        Expect-PathAdded $c
    }

    # A copy of the packages of FOLDER to change in a case.
    function Copy-Package($c) {
        $to = New-Item -ItemType Directory "$($c.Root)\packages\v9.9.10"
        Copy-Item -LiteralPath "$($shared.New)\$package", "$($shared.New)\SHA256SUMS.txt" -Destination $to.FullName
        $to.FullName
    }

    function Set-Sum([string]$In) { Set-Content -LiteralPath "$In\SHA256SUMS.txt" -Value "$((Get-FileHash -LiteralPath "$In\$package").Hash.ToLower())  $package" }

    # What Windows says when it refuses Action here, which is what it says to the script too.
    function Get-Refusal([scriptblock]$Action) {
        try { $null = & $Action } catch { return $_.Exception.GetBaseException().Message }
        throw "expected Windows to refuse $Action"
    }

    function Get-Address([string]$Path) { ([uri]$Path).AbsoluteUri }

    function Remove-Done($c) { Set-Content -LiteralPath $c.Record -Value @((Get-Content -LiteralPath $c.Record) -ne 'done') }

    function Wait-Window($Process) {
        for ($i = 0; $i -lt 300 -and !$Process.HasExited -and $Process.MainWindowHandle -eq 0; $i++) { Start-Sleep -Milliseconds 100; $Process.Refresh() }
        if ($Process.HasExited -or $Process.MainWindowHandle -eq 0) { throw 'expected a window, got none' }
    }

    function Start-Kronidas($c) {
        $p = [Diagnostics.Process]::Start((New-Start $c "$($c.Folder)\kronidas.exe"))
        $null = $c.Started.Add($p)
        Wait-Window $p
        $p
    }

    # A console that stands in the folder, so that Windows neither renames nor deletes it. It holds the folder before it
    # writes its first text. A rename that is tried earlier can leave it there without holding the folder.
    function Start-ConsoleInFolder($c) {
        $start = New-Start $c "$env:SystemRoot\System32\cmd.exe"
        $start.Arguments = '/k'
        $start.WorkingDirectory = $c.Folder
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $start.RedirectStandardOutput = $true
        $p = [Diagnostics.Process]::Start($start)
        $null = $c.Started.Add($p)
        $read = $p.StandardOutput.ReadAsync((New-Object char[] 1), 0, 1)
        if (!$read.Wait(10000) -or !$read.Result) {
            $end = if ($p.WaitForExit(1000)) { "it ended with exit code $($p.ExitCode)" } else { 'it is still running' }
            throw "expected text from the console in the folder, got none: $end"
        }
        try { [IO.Directory]::Move($c.Folder, "$($c.Folder).moved") }
        catch {
            if ($_.Exception.GetBaseException().HResult -eq 0x80070020) { return $p } # it is in use
            throw
        }
        [IO.Directory]::Move("$($c.Folder).moved", $c.Folder)
        throw 'expected the console to hold the folder, but Windows renamed it'
    }

    function Stop-Kronidas($Process) {
        Expect 'Kronidas to be closed' $false $Process.HasExited
        $null = $Process.CloseMainWindow()
        if (!$Process.WaitForExit(10000)) { throw 'expected Kronidas to close, got no end' }
    }

    # Every way in which a changed package stops an update.
    function Test-BadPackage($c, [string]$From, [string]$Reason, [switch]$Starts) {
        if (!$c.Real) { Install-Old $c }
        $before = Get-State $c
        $run = Install $c (Get-Address $From)
        if ($Starts) { Expect-DidNotStart $run "$notUpdated$Reason (" ')' } else { Expect-Failure $run "$notUpdated$Reason" }
        Expect-Same $c $before
    }

    function Test-PathRound($c, $Text, [string]$Kind, [switch]$InPath) {
        Set-PathValue $c $Text $Kind
        $check = { if ($InPath) { Expect-PathBefore $c } else { Expect-PathAdded $c } }
        Expect-Done (Install $c $shared.OldAddress) (Get-InstalledText $c '9.9.8' $shared.OldAddress -InPath:$InPath)
        Expect-Installed $c $shared.Old '9.9.8' (!$InPath)
        & $check
        Expect-Done (Install $c $shared.NewAddress) (Get-InstalledText $c $shared.Version $shared.NewAddress -Update)
        Expect-Installed $c $shared.New $shared.Version (!$InPath)
        & $check
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
    }
}

$cases = [ordered]@{
    'latest' = {
        $run = Install $c ''
        $release = (New-Item -ItemType Directory "$($c.Root)\release").FullName
        (New-Object Net.WebClient).DownloadFile("$($shared.Site)/releases/latest/download/$package", "$release\$package")
        $version = if (Test-Path -LiteralPath $c.Record) { (Get-Content -LiteralPath $c.Record)[0] -replace '^version ' }
        Expect-Done $run (Get-InstalledText $c $version '')
        Expect-Installed $c $release $version
        Expect-PathAdded $c
    }
    'again' = {
        $from = ''
        if (!$c.Real) { Install-Old $c; $from = $shared.OldAddress }
        $version = (Get-Content -LiteralPath $c.Record)[0] -replace '^version '
        $before = Get-State $c
        $text = @(if ($from) { "Taking the packages from $from" }) + "Kronidas $version is already installed in $($c.Folder). Nothing changed."
        Expect-Done (Install $c $from) $text
        Expect-Same $c $before
    }
    'again-gone' = {
        Install-Old $c
        $bad = Copy-Package $c
        [IO.File]::AppendAllText("$bad\$package", 'x')
        foreach ($name in 'LICENSE', 'kronidas.exe') {
            Remove-Item -LiteralPath "$($c.Folder)\$name"
            Expect-Done (Install $c $shared.OldAddress) (Get-InstalledText $c '9.9.8' $shared.OldAddress -Update)
            Expect-Installed $c $shared.Old '9.9.8'
            Expect-PathAdded $c
        }
        Remove-Item -LiteralPath "$($c.Folder)\kronidas.exe"
        Expect-Failure (Install $c (Get-Address $bad)) "${notInstalled}the sum of $package is not the one in SHA256SUMS.txt"
    }
    'sum' = {
        $from = Copy-Package $c
        [IO.File]::AppendAllText("$from\$package", 'x')
        Test-BadPackage $c $from "the sum of $package is not the one in SHA256SUMS.txt"
    }
    'update' = {
        if (!$c.Real) { Install-Old $c }
        Expect-Update $c @{ Path = "$($c.Env.Path);$($c.Folder)" } # as in a new console
    }
    'open' = {
        if (!$c.Real) { Install-Old $c }
        $run = Invoke-Child $c @"
`$p = Start-Process -FilePath '$($c.Shortcut)' -PassThru
`$null = `$p.Handle # or the exit code is lost
for (`$i = 0; `$i -lt 300 -and !`$p.HasExited -and `$p.MainWindowHandle -eq 0; `$i++) { Start-Sleep -Milliseconds 100; `$p.Refresh() }
`$p.MainModule.FileName
`$null = `$p.CloseMainWindow()
if (`$p.WaitForExit(10000)) { `$p.ExitCode } else { `$p.Kill(); 'did not close' }
`$env:Path = '$(Remove-Shims ([Environment]::GetEnvironmentVariable('Path', 'Machine')))' + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
(Get-Command kronidas).Source
(kronidas --version | Out-String) -match '^kronidas \d'
"@
        Expect-Done $run "$($c.Folder)\kronidas.exe", '0', "$($c.Folder)\kronidas.exe", 'True'
    }
    'smoke' = {
        $text = @(pwsh -NoProfile -File "$($shared.Tools)\smoke.ps1" "$($c.Folder)\kronidas.exe")
        foreach ($line in $text) { Write-Host $line }
        if ("$text" -notmatch '^ok:') { throw "expected ok: from smoke.ps1, got '$text'" }
    }
    'uninstall' = {
        if (!$c.Real) { Install-Old $c }
        $mine = "$($c.Roaming)\kronidas\settings.toml", "$($c.Local)\kronidas\session.json"
        foreach ($file in $mine) {
            $null = New-Item -ItemType Directory -Force (Split-Path $file)
            if (!(Test-Path -LiteralPath $file)) { Set-Content -LiteralPath $file -Value 'mine' }
        }
        $before = @(Get-FileHash -LiteralPath $mine | ForEach-Object Hash)
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
        Expect 'the settings and the session' $before @(Get-FileHash -LiteralPath $mine | ForEach-Object Hash)
    }
    'uninstall-file' = {
        Install-Old $c
        Set-Content -LiteralPath "$($c.Folder)\mine.txt" -Value 'mine'
        Expect-Done (Uninstall $c) (@(Get-UninstalledText $c) + "$($c.Folder) still has files that this script did not put there.")
        Expect 'what stays' 'mine.txt' @(Get-ChildItem -Force -LiteralPath $c.Folder | ForEach-Object Name)
        Expect 'the shortcut to be there' $false (Test-Path -LiteralPath $c.Shortcut)
        Expect-PathBefore $c
    }
    'uninstall-shortcut' = {
        foreach ($link in $shared.OtherLink, $shared.OtherKronidasLink) {
            Install-Old $c
            Copy-Item -LiteralPath $link -Destination $c.Shortcut
            Expect-Done (Uninstall $c) (Get-UninstalledText $c)
            Expect 'the shortcut to another program' (Get-FileHash -LiteralPath $link).Hash (Get-FileHash -LiteralPath $c.Shortcut).Hash
            Expect 'the folder to be there' $false (Test-Path -LiteralPath $c.Folder)
            Expect-PathBefore $c
            Remove-Item -LiteralPath $c.Shortcut
        }
    }
    'shortcut-full' = {
        # A shortcut that a person made has the whole address of the program, without a variable.
        $make = "[KronidasTry.Native]::SaveLink('$($c.Folder)\kronidas.exe', '$($c.Shortcut)')"
        Install-Old $c
        Expect-Done (Invoke-Child $c $make) ''
        Expect-Update $c
        Expect-Done (Invoke-Child $c $make) ''
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
    }
    'uninstall-in-use' = {
        Install-Old $c
        $p = Start-ConsoleInFolder $c
        Expect-Done (Uninstall $c) (@(Get-UninstalledText $c) + "$($c.Folder) is empty and stays, because something is using it.")
        Expect 'the folder, empty' "$($c.Folder)\" @(Get-State $c | Where-Object { $_ -notlike 'PATH *' -and $_ -notlike 'names *' })
        Expect-PathBefore $c
        $p.Kill()
        $p.WaitForExit()
        Install-Old $c
        Expect-PathAdded $c
    }
    'uninstall-held' = {
        Install-Old $c
        $held = [IO.File]::Open("$($c.Folder)\LICENSE", 'Open', 'Read', 'None')
        try {
            $reason = Get-Refusal { [IO.File]::Delete("$($c.Folder)\LICENSE") }
            $run = Uninstall $c
        } finally { $held.Close() }
        Expect-Failure $run "$notUninstalled$($c.Folder) did not change ($reason). $inUse"
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
    }
    'uninstall-readonly' = {
        Install-Old $c
        $file = Get-Item -LiteralPath "$($c.Folder)\LICENSE"
        $file.IsReadOnly = $true
        $reason = Get-Refusal { [IO.File]::Delete($file.FullName) }
        $run = Uninstall $c
        $file.IsReadOnly = $false
        Expect-Failure $run "$notUninstalled$($c.Folder) did not change ($reason). $inUse"
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
    }
    'uninstall-none' = {
        $before = Get-State $c
        Expect-Done (Uninstall $c) 'This script has not installed Kronidas here. Nothing changed.'
        Expect-Same $c $before
    }
    'uninstall-none-folder' = {
        $null = New-Item -ItemType Directory $c.Folder
        Set-Content -LiteralPath "$($c.Folder)\kronidas.exe" -Value 'mine'
        $before = Get-State $c
        Expect-Done (Uninstall $c) 'This script has not installed Kronidas here. Nothing changed.'
        Expect-Same $c $before
    }
    'no-sum' = {
        $from = Copy-Package $c
        Set-Content -LiteralPath "$from\SHA256SUMS.txt" -Value "$('0' * 64)  kronidas-linux-x64.tar.gz"
        Test-BadPackage $c $from "SHA256SUMS.txt does not have one sum for $package"
    }
    'two-sums' = {
        $from = Copy-Package $c
        Add-Content -LiteralPath "$from\SHA256SUMS.txt" -Value "$('0' * 64)  $package"
        Test-BadPackage $c $from "SHA256SUMS.txt does not have one sum for $package"
    }
    'no-package' = {
        $from = Copy-Package $c
        Remove-Item -LiteralPath "$from\$package"
        Test-BadPackage $c $from "$(Get-Address $from)/$package did not download" -Starts
    }
    'broken-zip' = {
        $from = Copy-Package $c
        $bytes = [IO.File]::ReadAllBytes("$from\$package")
        [IO.File]::WriteAllBytes("$from\$package", $bytes[0..([int]($bytes.Length / 2))])
        Set-Sum $from
        Test-BadPackage $c $from "$package did not unpack" -Starts
    }
    'no-program' = {
        $from = Copy-Package $c
        $zip = [IO.Compression.ZipFile]::Open("$from\$package", 'Update')
        $zip.GetEntry('kronidas-windows-x64/kronidas.exe').Delete()
        $zip.Dispose()
        Set-Sum $from
        Test-BadPackage $c $from "$package did not unpack" -Starts
    }
    'no-release' = {
        $before = Get-State $c
        $from = Get-Address "$($c.Root)\nothing\v1"
        Expect-DidNotStart (Install $c $from) "${notInstalled}$from/SHA256SUMS.txt did not download (" ')'
        Expect-Same $c $before
    }
    'no-published' = {
        # Answers as GitHub does for a repository with no release: it sends the person to the list of them.
        $before = Get-State $c
        $listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0
        $listener.Start()
        try {
            $address = "http://127.0.0.1:$($listener.LocalEndpoint.Port)"
            $child = Start-Installer $c '' -Address $address
            for ($i = 0; $i -lt 600 -and !$listener.Pending(); $i++) { Start-Sleep -Milliseconds 100 }
            if (!$listener.Pending()) { throw "expected a question for the latest release, got $((Wait-Child $child).Reason)" }
            $client = $listener.AcceptTcpClient()
            $stream = $client.GetStream()
            $null = $stream.Read((New-Object byte[] 8192), 0, 8192)
            $answer = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 302 Found`r`nLocation: $address/releases`r`nContent-Length: 0`r`nConnection: close`r`n`r`n")
            $stream.Write($answer, 0, $answer.Length)
            $client.Close()
        } finally { $listener.Stop() }
        Expect-Failure (Wait-Child $child) "${notInstalled}GitHub shows no published release"
        Expect-Same $c $before
    }
    'running' = {
        Install-Old $c
        $p = Start-Kronidas $c
        $before = Get-State $c
        Expect-Done (Install $c $shared.OldAddress) "Taking the packages from $($shared.OldAddress)", "Kronidas 9.9.8 is already installed in $($c.Folder). Nothing changed."
        Expect-Same $c $before
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$close"
        Expect-Same $c $before
        Stop-Kronidas $p
        Expect-Update $c
    }
    'running-not-done' = {
        Install-Old $c
        Remove-Done $c
        $p = Start-Kronidas $c
        $before = Get-State $c
        Expect-Failure (Install $c $shared.OldAddress) "$notInstalled$close"
        Expect-Same $c $before
        Stop-Kronidas $p
    }
    'running-uninstall' = {
        Install-Old $c
        $p = Start-Kronidas $c
        $before = Get-State $c
        Expect-Failure (Uninstall $c) "$notUninstalled$close"
        Expect-Same $c $before
        Stop-Kronidas $p
        Remove-Done $c
        Remove-Item -LiteralPath "$($c.Folder)\OpenConsole.exe" # as after an uninstall cut short
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
    }
    'running-console' = {
        Install-Old $c
        $start = New-Start $c "$($c.Folder)\OpenConsole.exe"
        $start.Arguments = '--headless cmd.exe /k'
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $start.RedirectStandardOutput = $true
        $p = [Diagnostics.Process]::Start($start)
        $null = $c.Started.Add($p)
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$close"
        Expect 'OpenConsole.exe to be closed' $false $p.HasExited
        Expect-Same $c $before
    }
    'running-short' = {
        $short = New-Object Text.StringBuilder 1024
        $null = [KronidasTry.Native]::GetShortPathName($c.Local, $short, 1024)
        if (!"$short" -or "$short" -eq $c.Local) { throw 'LEFT OUT: this disk gives no short names' }
        Install-Old $c
        $run = Invoke-Child $c "(Start-Process -FilePath '$($c.Shortcut)' -PassThru).Id"
        $p = [Diagnostics.Process]::GetProcessById([int]$run.Lines[0])
        $null = $c.Started.Add($p)
        Wait-Window $p
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress -With @{ LOCALAPPDATA = "$short" }) "$notUpdated$close"
        Expect-Same $c $before
        Stop-Kronidas $p
    }
    'in-use' = {
        Install-Old $c
        $null = Start-ConsoleInFolder $c
        $before = Get-State $c
        $reason = Get-Refusal { [IO.Directory]::Move($c.Folder, "$($c.Folder).old") }
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$($c.Folder) did not change ($reason). $inUse"
        Expect-Same $c $before
    }
    'undo' = {
        # Holds the record of the new files, so that their folder cannot take the place of the old one.
        Install-Old $c
        $before = Get-State $c
        $child = Start-Installer $c $shared.BigAddress
        $held = $null
        while (!$held -and !$child.Process.HasExited) {
            try { $held = [IO.File]::Open("$($c.Folder).new\installed.txt", 'Open', 'Read', 'ReadWrite') } catch { Start-Sleep -Milliseconds 5 }
        }
        try {
            $run = Wait-Child $child
            $reason = Get-Refusal { [IO.Directory]::Move("$($c.Folder).new", "$($c.Folder).moved") }
        } finally { if ($held) { $held.Close() } }
        Expect-Failure $run "$notUpdated$($c.Folder).new did not change ($reason). $inUse"
        [IO.Directory]::Delete("$($c.Folder).new", $true)
        Expect-Same $c $before
    }
    'undo-stopped' = {
        # Stops the script as Ctrl+C does. The open record keeps it trying the second rename for a moment.
        Install-Old $c
        $before = Get-State $c
        $run = Invoke-Child $c @"
`$ps = [powershell]::Create().AddScript((Get-Content -Raw -LiteralPath '$($shared.Script)'))
`$result = `$ps.BeginInvoke()
`$held = `$null
while (!`$held -and !`$result.IsCompleted) {
    try { `$held = [IO.File]::Open('$($c.Folder).new\installed.txt', 'Open', 'Read', 'ReadWrite') } catch { Start-Sleep -Milliseconds 5 }
}
while (!(Test-Path -LiteralPath '$($c.Folder).old') -and !`$result.IsCompleted) { Start-Sleep -Milliseconds 5 }
`$ps.Stop()
"`$(`$ps.InvocationStateInfo.State)"
"@ @{ KRONIDAS_INSTALL_FROM = $shared.BigAddress }
        Expect-Done $run 'Stopped'
        if (Test-Path -LiteralPath "$($c.Folder).new") { [IO.Directory]::Delete("$($c.Folder).new", $true) }
        Expect-Same $c $before
    }
    'not-finished' = {
        $menu = Split-Path $c.Shortcut
        Remove-Item -LiteralPath $menu
        Set-Content -LiteralPath $menu -Value 'not a folder'
        Expect-DidNotStart (Install $c $shared.OldAddress) "Kronidas 9.9.8 is in $($c.Folder) but not finished (" '). Run the same line again.'
        Expect 'a record that is done' $false ((Get-Content -LiteralPath $c.Record) -contains 'done')
        Expect-PathBefore $c
        Remove-Item -LiteralPath $menu
        Install-Old $c
        Expect-PathAdded $c
    }
    'foreign-folder' = {
        $null = New-Item -ItemType Directory $c.Folder
        Set-Content -LiteralPath "$($c.Folder)\kronidas.exe" -Value 'mine'
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notInstalled$($c.Folder) $notOurs"
        Expect-Same $c $before
    }
    'foreign-file' = {
        Install-Old $c
        Set-Content -LiteralPath "$($c.Folder)\mine.txt" -Value 'mine'
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$($c.Folder)\mine.txt $notOurs"
        Expect-Same $c $before
    }
    'foreign-shortcut' = {
        foreach ($link in $shared.OtherLink, $shared.OtherKronidasLink) {
            Copy-Item -LiteralPath $link -Destination $c.Shortcut
            $before = Get-State $c
            Expect-Failure (Install $c $shared.NewAddress) "$notInstalled$($c.Shortcut) $notOurs"
            Expect-Same $c $before
        }
    }
    'leftovers-new' = {
        Install-Old $c
        $null = New-Item -ItemType Directory "$($c.Folder).new\kronidas-windows-x64"
        Set-Content -LiteralPath "$($c.Folder).new\installed.txt" -Value 'version 9.9.9'
        Set-Content -LiteralPath "$($c.Folder).new\kronidas-windows-x64\kronidas.exe" -Value 'half'
        Expect-Update $c
    }
    'leftovers-new-empty' = {
        Install-Old $c
        $null = New-Item -ItemType Directory "$($c.Folder).new"
        Expect-Update $c
    }
    'leftovers-new-foreign' = {
        Install-Old $c
        $null = New-Item -ItemType Directory "$($c.Folder).new"
        Set-Content -LiteralPath "$($c.Folder).new\mine.txt" -Value 'mine'
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$($c.Folder).new $notOurs"
        Expect-Same $c $before
    }
    'leftovers-old-empty' = {
        Install-Old $c
        $null = New-Item -ItemType Directory "$($c.Folder).old"
        Expect-Update $c
    }
    'leftovers-old-foreign' = {
        Install-Old $c
        $null = New-Item -ItemType Directory "$($c.Folder).old"
        Set-Content -LiteralPath "$($c.Folder).old\mine.txt" -Value 'mine'
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$($c.Folder).old $notOurs"
        Expect-Same $c $before
    }
    'leftovers-old-back' = {
        # Without a package to install, only the old version can be in the folder afterwards.
        Install-Old $c
        $before = Get-State $c
        $from = Get-Address "$($c.Root)\nothing\v1"
        foreach ($empty in $false, $true) {
            Rename-Item -LiteralPath $c.Folder 'Kronidas.old'
            if ($empty) { $null = New-Item -ItemType Directory $c.Folder }
            Expect-DidNotStart (Install $c $from) "${notUpdated}$from/SHA256SUMS.txt did not download (" ')'
            Expect-Same $c $before
        }
        Expect-Done (Invoke-Child $c "(& '$($c.Folder)\kronidas.exe' --version | Out-String) -match '^kronidas \d'") 'True'
        Expect-Update $c
    }
    'leftovers-both' = {
        Install-Old $c
        Copy-Item -Recurse -LiteralPath $c.Folder -Destination "$($c.Folder).old"
        Expect-Update $c
        Copy-Item -Recurse -LiteralPath $c.Folder -Destination "$($c.Folder).old"
        Expect-Done (Install $c $shared.NewAddress) "Taking the packages from $($shared.NewAddress)", "Kronidas $($shared.Version) is already installed in $($c.Folder). Nothing changed."
        Expect-Installed $c $shared.New $shared.Version
    }
    'leftovers-both-foreign' = {
        Install-Old $c
        Copy-Item -Recurse -LiteralPath $c.Folder -Destination "$($c.Folder).old"
        Set-Content -LiteralPath "$($c.Folder).old\mine.txt" -Value 'mine'
        $before = Get-State $c
        Expect-Failure (Install $c $shared.NewAddress) "$notUpdated$($c.Folder).old\mine.txt $notOurs"
        Expect-Same $c $before
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect 'what stays' "$($c.Folder).old\", "$($c.Folder).old\mine.txt" @(Get-State $c | Where-Object { $_ -notlike 'PATH *' -and $_ -notlike 'names *' } | ForEach-Object { $_ -replace 'mine\.txt .*', 'mine.txt' })
        Expect-PathBefore $c
    }
    'leftovers-both-bad-record' = {
        Install-Old $c
        Copy-Item -Recurse -LiteralPath $c.Folder -Destination "$($c.Folder).old"
        [IO.File]::WriteAllText($c.Record, '')
        $before = Get-State $c
        $reason = "$($c.Record) cannot be read: it has no version or no sum"
        Expect-Failure (Install $c $shared.NewAddress) "$notInstalled$reason$moveIt"
        Expect-Same $c $before
        Expect-Failure (Uninstall $c) "$notUninstalled$reason"
        Expect-Same $c $before
    }
    'leftovers-not-done' = {
        Install-Old $c
        Remove-Done $c
        Remove-Item -LiteralPath "$($c.Folder)\LICENSE", "$($c.Folder)\kronidas.exe", $c.Shortcut
        Expect-Done (Install $c $shared.OldAddress) ((Get-InstalledText $c '9.9.8' $shared.OldAddress -InPath))
        Expect-Installed $c $shared.Old '9.9.8'
        Expect-PathAdded $c
    }
    'leftovers-uninstall' = {
        Install-Old $c
        Rename-Item -LiteralPath $c.Folder 'Kronidas.old'
        $null = New-Item -ItemType Directory "$($c.Folder).new"
        Set-Content -LiteralPath "$($c.Folder).new\installed.txt" -Value 'version 9.9.9'
        Set-Content -LiteralPath "$($c.Folder).new\kronidas.exe" -Value 'half'
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
    }
    'leftovers-uninstall-foreign' = {
        Install-Old $c
        foreach ($end in 'old', 'new') {
            $null = New-Item -ItemType Directory "$($c.Folder).$end"
            Set-Content -LiteralPath "$($c.Folder).$end\mine.txt" -Value 'mine'
        }
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect 'the folder to be there' $false (Test-Path -LiteralPath $c.Folder)
        foreach ($end in 'old', 'new') { Expect "what stays in Kronidas.$end" 'mine.txt' @(Get-ChildItem -LiteralPath "$($c.Folder).$end" | ForEach-Object Name) }
    }
    'stopped' = {
        Install-Old $c
        $before = Get-State $c
        $child = Start-Installer $c $shared.BigAddress
        while (!(Test-Path -Path "$($c.Folder).new\kronidas-windows-x64\*") -and !$child.Process.HasExited) { Start-Sleep -Milliseconds 5 }
        $child.Process.Kill()
        $child.Process.WaitForExit()
        Expect 'a record in Kronidas.new' $true (Test-Path -LiteralPath "$($c.Folder).new\installed.txt")
        Expect 'the old version and PATH' @($before) @(Get-State $c | Where-Object { !$_.StartsWith("$($c.Folder).new") })
        Get-ChildItem -LiteralPath $c.Temp -Filter 'kronidas-*' | Remove-Item -Recurse -Force
        Expect-Done (Install $c $shared.BigAddress) (Get-InstalledText $c '9.9.11' $shared.BigAddress -Update)
        Expect-Installed $c $shared.Big '9.9.11'
        Expect-PathAdded $c
    }
    'bad-record' = {
        Install-Old $c
        Set-Content -LiteralPath "$($c.Local)\Programs\x" -Value 'mine'
        $good = @(Get-Content -LiteralPath $c.Record)
        foreach ($bad in 'file ..\x', 'file a/x', 'file C:x', 'file ..', 'folder x') {
            Set-Content -LiteralPath $c.Record -Value ($good[0..2] + $bad + $good[3..($good.Count - 1)])
            $before = Get-State $c
            Expect-Failure (Uninstall $c) "$notUninstalled$($c.Record) cannot be read: $bad"
            Expect-Same $c $before
        }
        Expect 'the file of the person' $true (Test-Path -LiteralPath "$($c.Local)\Programs\x")
        $reason = "$($c.Record) cannot be read: it has no version or no sum"
        foreach ($lines in @(), @($good -notlike 'version *'), @($good -notlike 'sum *')) {
            [IO.File]::WriteAllLines($c.Record, [string[]]$lines)
            $before = Get-State $c
            Expect-Failure (Install $c $shared.NewAddress) "$(if ($lines) { $notUpdated } else { $notInstalled })$reason$moveIt"
            Expect-Same $c $before
            Expect-Failure (Uninstall $c) "$notUninstalled$reason"
            Expect-Same $c $before
        }
    }
    'scoop' = {
        $before = Get-State $c
        $scoop = "$($c.Root)\other scoop"
        $null = New-Item -ItemType Directory "$($c.Profile)\scoop\apps\kronidas", "$scoop\apps\kronidas", "$($c.Root)\shims"
        Copy-Item "$env:SystemRoot\System32\where.exe" "$($c.Root)\shims\kronidas.exe"
        $ways = @{}, @{ SCOOP = $scoop }, @{ SCOOP = $c.NoScoop; SCOOP_GLOBAL = $scoop }, @{ SCOOP = $c.NoScoop; Path = "$($c.Env.Path);$($c.Root)\shims" }
        foreach ($way in $ways) {
            Expect-Failure (Install $c $shared.NewAddress -With $way) "${notInstalled}Scoop installed it. Use: scoop update kronidas"
            Expect-Same $c $before
        }
    }
    'arm64' = {
        $before = Get-State $c
        $arm = 'kronidas-windows-arm64.zip'
        $key = "Software\KronidasTry-$($c.Id)\Machine"
        $environment = "HKEY_CURRENT_USER\$key\SYSTEM\CurrentControlSet\Control\Session Manager\Environment"
        # As an x64 PowerShell sees the computer on Windows ARM64.
        [Microsoft.Win32.Registry]::SetValue($environment, 'PROCESSOR_ARCHITECTURE', 'AMD64')
        [Microsoft.Win32.Registry]::SetValue($environment, 'PROCESSOR_ARCHITEW6432', 'ARM64')
        # Windows PowerShell cannot load a module without the real key, so these come first.
        $first = "Import-Module Microsoft.PowerShell.Management, Microsoft.PowerShell.Utility`n`$machine = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Machine')`n`$null = [KronidasTry.Native]::RegOverridePredefKey([IntPtr]-2147483646, `$machine.Handle.DangerousGetHandle())"
        # A release from before Windows ARM64 has only the x64 package.
        $old = Copy-Package $c
        Set-Sum $old
        Expect-Failure (Install $c (Get-Address $old) -First $first) "${notInstalled}this release has no package for Windows ARM64 ($arm)"
        Expect-Same $c $before
        # Native ARM64 PowerShell has only PROCESSOR_ARCHITECTURE.
        [Microsoft.Win32.Registry]::SetValue($environment, 'PROCESSOR_ARCHITECTURE', 'ARM64')
        [Microsoft.Win32.Registry]::SetValue($environment, 'PROCESSOR_ARCHITEW6432', '')
        Expect-Done (Install $c $shared.NewAddress -First $first) (Get-InstalledText $c $shared.Version $shared.NewAddress)
        Expect-Installed $c $shared.New $shared.Version -File $arm
        $null = New-Item -ItemType Directory "$($c.Profile)\scoop\apps\kronidas"
        Expect-Done (Uninstall $c $first) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
    }
    'language-mode' = {
        $before = Get-State $c
        $run = Install $c $shared.NewAddress -First "`$ExecutionContext.SessionState.LanguageMode = 'ConstrainedLanguage'"
        Expect-Failure $run "${notInstalled}PowerShell is in ConstrainedLanguage mode here, which does not let this script work"
        Expect-Same $c $before
    }
    'session' = {
        $run = Invoke-Child $c @"
`$Uninstall = 'mine'
`$ErrorActionPreference = 'Continue'
`$ProgressPreference = 'Continue'
Set-StrictMode -Version Latest
Set-Location -LiteralPath '$($c.Roaming)'
Get-Content -Raw -LiteralPath '$($shared.Script)' | iex
"`$Uninstall `$ErrorActionPreference `$ProgressPreference `$PWD"
"@ @{ KRONIDAS_INSTALL_FROM = $shared.OldAddress }
        Expect-Done $run (@(Get-InstalledText $c '9.9.8' $shared.OldAddress) + "mine Continue Continue $($c.Roaming)")
    }
    'path-absent' = { Test-PathRound $c $null 'none' }
    'path-empty' = { Test-PathRound $c '' 'ExpandString' }
    'path-sz' = { Test-PathRound $c 'C:\a;C:\b' 'String' }
    'path-semicolon' = { Test-PathRound $c '%USERPROFILE%\bin;C:\a;' 'ExpandString' }
    'path-there' = { Test-PathRound $c "C:\a;$($c.Folder);C:\b" 'ExpandString' -InPath }
    'path-variable' = { Test-PathRound $c 'C:\a;%LOCALAPPDATA%\programs\KRONIDAS\;C:\b' 'ExpandString' -InPath }
    'path-quotes' = { Test-PathRound $c "C:\a;`"$($c.Folder)`"" 'ExpandString' -InPath }
    'path-tools' = { Test-PathRound $c "C:\a;$($c.Folder)-tools;C:\b" 'ExpandString' }
    'path-first' = {
        Set-PathValue $c $null 'none'
        Install-Old $c
        Expect-PathAdded $c
        Set-PathValue $c "$($c.Folder);C:\b" 'ExpandString'
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Path $c 'C:\b' 'ExpandString'
    }
    'path-taken-out' = {
        Install-Old $c
        Set-PathValue $c 'C:\a;C:\b' 'ExpandString'
        Expect-Done (Uninstall $c) (Get-UninstalledText $c)
        Expect-Gone $c
        Expect-PathBefore $c
    }
}
if ($Real) { $names = 'latest', 'again', 'sum', 'update', 'open', 'smoke', 'uninstall' }
else { $names = @($cases.Keys) -ne 'smoke' }
$names = @($names -like $Case)

# Runs one case in a place of its own and gives back its line.
$runCase = {
    param($shared, [string]$Name, [string]$Id, [string]$Body, [string]$Functions)
    . ([scriptblock]::Create($Functions))
    try {
        $c = New-Place $Name $Id
        $null = & ([scriptblock]::Create($Body))
        "ok $Name"
    } catch {
        if ("$_" -like 'LEFT OUT: *') { "left out $Name`: $("$_".Substring(10))" }
        else { "FAILED $Name`: $("$_" -replace '\s*\n\s*', ' / ')" }
    } finally {
        if ($c) { Remove-Place $c }
    }
}

$work = Join-Path ([IO.Path]::GetTempPath().TrimEnd('\')) "kronidas-install-$PID"
$ids = $names | ForEach-Object { [guid]::NewGuid().ToString() }
$links = @(Get-ChildItem "$env:ProgramData\kronidas-*.lnk" | ForEach-Object Name)
$pool = $null
$failed = 0
try {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $null = New-Item -ItemType Directory $work
    $shared = @{
        Real = [bool]$Real; Work = $work; Tools = $PSScriptRoot; Shell = (Get-Process -Id $PID).Path
        Script = Join-Path (Split-Path $PSScriptRoot) 'install.ps1'; Site = 'https://github.com/waner11/kronidas'
        New = (Resolve-Path -LiteralPath $Folder).ProviderPath.TrimEnd('\')
    }
    Add-Type -OutputAssembly "$work\native.dll" -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text;
namespace KronidasTry {
    public static class Native {
        [DllImport("advapi32.dll")] public static extern int RegOverridePredefKey(IntPtr key, IntPtr other);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetShortPathName(string path, StringBuilder result, uint size);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern uint GetLongPathName(string path, StringBuilder result, uint size);

        // WScript.Shell refuses a target with letters outside the code page, and this does not.
        public static void SaveLink(string target, string place) {
            object link = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
            ((IShellLinkW)link).SetPath(target);
            ((System.Runtime.InteropServices.ComTypes.IPersistFile)link).Save(place, true);
        }
    }
    // Only the last method is called; the others keep its place in the interface.
    [ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellLinkW {
        void A(); void B(); void C(); void D(); void E(); void F(); void G(); void H(); void I();
        void J(); void K(); void L(); void M(); void N(); void O(); void P(); void Q();
        void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
    }
}
'@
    $null = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes("$work\native.dll"))
    . $tools
    $long = New-Object Text.StringBuilder 1024 # the temporary folder of a runner has a short name, RUNNER~1
    $null = [KronidasTry.Native]::GetLongPathName($work, $long, 1024)
    $work = "$long"
    $shared.Work, $shared.Native, $shared.Old, $shared.Big, $shared.OtherLink = $work, "$work\native.dll", "$work\v9.9.8", "$work\v9.9.11", "$work\other.lnk"
    $shared.OtherKronidasLink = "$work\other-kronidas.lnk"
    $shared.Version = (Split-Path -Leaf $shared.New) -replace '^v'
    foreach ($other in @($shared.OtherLink, "$env:SystemRoot\System32\notepad.exe"), @($shared.OtherKronidasLink, "$env:SystemDrive\Programs\Kronidas\kronidas.exe")) {
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut($other[0])
        $link.TargetPath = $other[1]
        $link.Save()
    }
    # The older package has one file more. The big one takes a moment to unpack, so that a case can stop it there.
    foreach ($made in @{ At = $shared.Old; File = 'older.txt'; Size = 6 }, @{ At = $shared.Big; File = 'big.bin'; Size = 400MB }) {
        $null = New-Item -ItemType Directory $made.At
        Copy-Item -LiteralPath "$($shared.New)\$package" -Destination $made.At
        $zip = [IO.Compression.ZipFile]::Open("$($made.At)\$package", 'Update')
        $stream = $zip.CreateEntry("kronidas-windows-x64/$($made.File)", 'Fastest').Open()
        $stream.SetLength($made.Size)
        $stream.Close()
        $zip.Dispose()
        Set-Sum $made.At
    }
    foreach ($name in 'New', 'Old', 'Big') { $shared["${name}Address"] = Get-Address $shared[$name] }

    if ($Real) {
        # Each case goes on from what the one before it left, in the same place.
        $c = New-Place 'real' ''
        $lines = @(foreach ($name in $names) {
            try { $null = & $cases[$name]; $line = "ok $name" } catch { $line = "FAILED $name`: $("$_" -replace '\s*\n\s*', ' / ')" }
            Write-Host $line
            $line
        })
        Remove-Place $c
    } else {
        $pool = [runspacefactory]::CreateRunspacePool(1, 6)
        $pool.Open()
        $jobs = for ($i = 0; $i -lt $names.Count; $i++) {
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            $null = $ps.AddScript("$runCase").AddArgument($shared).AddArgument($names[$i]).AddArgument(@($ids)[$i]).AddArgument("$($cases[$names[$i]])").AddArgument("$tools")
            @{ Shell = $ps; Result = $ps.BeginInvoke() }
        }
        $lines = @(foreach ($job in $jobs) {
            $line = "$($job.Shell.EndInvoke($job.Result))"
            Write-Host $line
            $line
        })
    }
    $left = @(Get-ChildItem "$env:ProgramData\kronidas-*.lnk" | Where-Object { $links -notcontains $_.Name })
    if ($left) { # another run of this suite has such files for a moment
        Start-Sleep -Seconds 3
        $left = @($left | Where-Object { Test-Path -LiteralPath $_.FullName })
    }
    if ($left) { "FAILED: left in ${env:ProgramData}: $left"; $failed++ }
    $ok = @($lines -like 'ok *').Count
    $tried = @($lines -notlike 'left out *').Count
    "RESULT $ok of $tried"
    if ($ok -ne $tried -or !$tried) { $failed++ }
} finally {
    if ($pool) { $pool.Dispose() }
    if (!$Real) { foreach ($id in $ids) { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree("Software\KronidasTry-$id", $false) } }
    if (Test-Path -LiteralPath $work) { [IO.Directory]::Delete($work, $true) }
}
if ($failed) { exit 1 }
