# Installs the latest release of Kronidas for the person who runs it, or updates the one that is there:
#   irm https://raw.githubusercontent.com/waner11/kronidas/main/install.ps1 | iex
# Uninstalls it, and leaves the settings and the session:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/waner11/kronidas/main/install.ps1))) -Uninstall
# It runs inside the console of the person, so it throws when it fails: ending the process would close that console.
& {
    param([switch]$Uninstall)
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    Set-StrictMode -Off
    $site = 'https://github.com/waner11/kronidas/releases'
    $package = 'kronidas-windows-x64.zip'
    $folder = "$env:LOCALAPPDATA\Programs\Kronidas"
    $old = "$folder.old"
    $new = "$folder.new"
    $shortcut = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Kronidas.lnk"

    # An antivirus can take the program away later, so the record alone does not say that it is there.
    function Test-Finished {
        if (!(Test-Path -LiteralPath "$folder\installed.txt")) { return $false }
        $lines = @(Get-Content -LiteralPath "$folder\installed.txt")
        foreach ($line in $lines -clike 'file *') {
            if (!(Test-Path -LiteralPath "$folder\$($line -creplace '^file ')")) { return $false }
        }
        $lines -ccontains 'done'
    }

    function Get-FailureStart {
        if ($Uninstall) { 'Kronidas was not uninstalled: ' }
        elseif (Test-Finished) { 'Kronidas was not updated, and the version that was there still works: ' }
        else { 'Kronidas was not installed: ' }
    }

    function Get-Reason($Failure) { $Failure.Exception.GetBaseException().Message }

    # An antivirus can hold new files for a moment, so a rename or a deletion gets some tries.
    function Invoke-Patiently([string]$In, [scriptblock]$Action) {
        for ($try = 1; ; $try++) {
            try { & $Action; return }
            catch {
                if ($try -eq 5) { throw "$In did not change ($(Get-Reason $_)). If something is using it, close Kronidas and any console that is in that folder" }
            }
            Start-Sleep -Milliseconds 200
        }
    }

    function Move-Folder([string]$From, [string]$To) { Invoke-Patiently $From { [IO.Directory]::Move($From, $To) } }

    function Get-Kind([string]$In) {
        if (!(Test-Path -LiteralPath $In)) { 'absent' }
        elseif (Test-Path -LiteralPath "$In\installed.txt" -PathType Leaf) { 'ours' }
        elseif ((Test-Path -LiteralPath $In -PathType Container) -and !(Get-ChildItem -Force -LiteralPath $In)) { 'empty' }
        else { 'other' }
    }

    function Stop-BadRecord([string]$In, [string]$Why) {
        $advice = if (!$Uninstall) { '. Move that folder somewhere else and run the same line again' }
        throw "$In\installed.txt cannot be read: $Why$advice"
    }

    function Read-Record([string]$In) {
        $record = @{ Version = ''; Sum = ''; PathAdded = $false; Files = @(); Done = $false }
        foreach ($line in [IO.File]::ReadAllLines("$In\installed.txt")) {
            if ($line -cmatch '^version (.+)$') { $record.Version = $Matches[1] }
            elseif ($line -cmatch '^sum ([0-9a-f]{64})$') { $record.Sum = $Matches[1] }
            elseif ($line -ceq 'path added') { $record.PathAdded = $true }
            elseif ($line -cmatch '^file ([^\\/:]+)$' -and !$line.Contains('..')) { $record.Files += $Matches[1] }
            elseif ($line -ceq 'done') { $record.Done = $true }
            else { Stop-BadRecord $In $line }
        }
        if (!$record.Version -or !$record.Sum) { Stop-BadRecord $In 'it has no version or no sum' }
        $record
    }

    function Write-Record([string]$In, $Record) {
        $lines = @("version $($Record.Version)", "sum $($Record.Sum)")
        if ($Record.PathAdded) { $lines += 'path added' }
        foreach ($name in $Record.Files) { $lines += "file $name" }
        if ($Record.Done) { $lines += 'done' }
        [IO.File]::WriteAllText("$In\installed.txt", ($lines -join "`n") + "`n")
    }

    function Remove-Installed([string]$In) {
        $record = Read-Record $In
        # The record goes last, so that a run cut short here can be finished by the next one.
        foreach ($name in $record.Files + 'installed.txt') { Invoke-Patiently $In { [IO.File]::Delete("$In\$name") } }
        if ((Get-Kind $In) -eq 'empty') { Invoke-Patiently $In { [IO.Directory]::Delete($In) } }
    }

    function Stop-NotOurs([string]$What) { throw "$What is not from this script. Move it somewhere else and run the same line again" }

    function Assert-OnlyOurs([string]$In) {
        $kind = Get-Kind $In
        if ($kind -eq 'other') { Stop-NotOurs $In }
        if ($kind -ne 'ours') { return }
        $known = (Read-Record $In).Files + 'installed.txt'
        foreach ($name in Get-ChildItem -Force -LiteralPath $In | ForEach-Object Name) { if ($known -notcontains $name) { Stop-NotOurs "$In\$name" } }
    }

    # What an interrupted run left. Uninstalling leaves alone what is not ours, and installing stops for it.
    function Clear-Leftovers {
        if (!$Uninstall) { foreach ($path in $new, $old) { if ((Get-Kind $path) -eq 'other') { Stop-NotOurs $path } } }
        if ((Get-Kind $new) -in 'ours', 'empty') { Invoke-Patiently $new { [IO.Directory]::Delete($new, $true) } }
        $kind = Get-Kind $folder
        switch (Get-Kind $old) {
            'empty' { Invoke-Patiently $old { [IO.Directory]::Delete($old) } }
            'ours' {
                if ($kind -eq 'ours') {
                    $null = Read-Record $folder # before anything of the old version is deleted
                    if (!$Uninstall) { Assert-OnlyOurs $old }
                    Remove-Installed $old
                } elseif ($kind -in 'absent', 'empty') {
                    if ($kind -eq 'empty') { Invoke-Patiently $folder { [IO.Directory]::Delete($folder) } }
                    Move-Folder $old $folder
                }
            }
        }
    }

    # Windows lets the folder of a running program be renamed, so each file is asked for alone.
    function Assert-Closed($Files) {
        foreach ($name in @($Files) -match '\.(exe|dll)$') {
            for ($try = 1; ; $try++) {
                try { [IO.File]::Open("$folder\$name", 'Open', 'ReadWrite', 'None').Close(); break }
                catch {
                    if ($_.Exception.GetBaseException().HResult -ne 0x80070020) { break } # only this one says that it is in use
                    if ($try -eq 5) { throw 'close Kronidas first, and run the same line in another console' }
                }
                Start-Sleep -Milliseconds 200
            }
        }
    }

    function Assert-NoScoop {
        $own = if ($env:SCOOP) { $env:SCOOP } else { "$env:USERPROFILE\scoop" }
        $global = if ($env:SCOOP_GLOBAL) { $env:SCOOP_GLOBAL } else { "$env:ProgramData\scoop" }
        $shims = Get-Command kronidas -All -CommandType Application -ErrorAction Ignore |
            Where-Object { (Split-Path -Leaf (Split-Path $_.Path)) -eq 'shims' }
        if ($shims -or (Test-Path -LiteralPath "$own\apps\kronidas") -or (Test-Path -LiteralPath "$global\apps\kronidas")) {
            throw 'Scoop installed it. Use: scoop update kronidas'
        }
    }

    function Get-Download([string]$Address, [string]$To) {
        try { (New-Object Net.WebClient).DownloadFile($Address, $To) }
        catch { throw "$Address did not download ($(Get-Reason $_))" }
    }

    # GitHub sends this address to the one of the latest published release, never to a draft.
    function Get-LatestVersion {
        $request = [Net.WebRequest]::Create("$site/latest")
        $request.AllowAutoRedirect = $false
        try {
            $answer = $request.GetResponse()
            $location = $answer.Headers['Location']
            $answer.Close()
        } catch { throw "$site/latest did not download ($(Get-Reason $_))" }
        if ($location -cnotmatch '/releases/tag/v([0-9A-Za-z.+-]+)$') { throw 'GitHub shows no published release' }
        $Matches[1]
    }

    function Expand-Package([string]$Zip) {
        try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $new)
            $inside = "$new\$($package -replace '\.zip$', '')"
            if (!(Test-Path -LiteralPath "$inside\kronidas.exe" -PathType Leaf)) { throw 'it has no kronidas.exe' }
            foreach ($file in [IO.Directory]::GetFiles($inside)) {
                $name = [IO.Path]::GetFileName($file)
                Invoke-Patiently $new { [IO.File]::Move($file, "$new\$name") }
                $name
            }
            [IO.Directory]::Delete($inside) # fails if the package has a folder, which the record cannot name
        } catch { throw "$package did not unpack ($(Get-Reason $_))" }
    }

    # WScript.Shell refuses a place and a target with letters outside the code page. So the shortcut is made in
    # ProgramData and names its target with a variable.
    function Write-Shortcut {
        $made = "$env:ProgramData\kronidas-$([guid]::NewGuid()).lnk"
        try {
            $link = (New-Object -ComObject WScript.Shell).CreateShortcut($made)
            $link.TargetPath = '%LOCALAPPDATA%\Programs\Kronidas\kronidas.exe'
            $link.WorkingDirectory = '%USERPROFILE%'
            $link.Save()
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($shortcut))
            [IO.File]::Copy($made, $shortcut, $true)
        } finally { [IO.File]::Delete($made) }
    }

    # WScript.Shell cannot read it back with those letters either, so this looks for the program in its bytes. Without
    # the zeros, an address looks the same there with one byte for each letter and with two.
    function Test-OurShortcut {
        if (!(Test-Path -LiteralPath $shortcut -PathType Leaf)) { return $false }
        $latin = [Text.Encoding]::GetEncoding(28591)
        $text = $latin.GetString([IO.File]::ReadAllBytes($shortcut)).Replace("`0", '')
        foreach ($program in '%LOCALAPPDATA%\Programs\Kronidas\kronidas.exe', "$folder\kronidas.exe") {
            $part = $latin.GetString([Text.Encoding]::Unicode.GetBytes($program)).Replace("`0", '')
            if ($text.IndexOf($part, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        }
        $false
    }

    function Get-PathText($Key) { [string]$Key.GetValue('Path', '', 'DoNotExpandEnvironmentNames') }

    function Test-InPath {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
        try { $parts = (Get-PathText $key).Split(';') } finally { $key.Close() }
        foreach ($part in $parts) {
            if ([Environment]::ExpandEnvironmentVariables($part).Replace('"', '').TrimEnd('\') -eq $folder) { return $true }
        }
        $false
    }

    # Writes PATH itself and not with [Environment], which would replace each %NAME% in it by its value.
    function Set-PathText($Key, [string]$Text) {
        if ($Text) {
            $kind = if ($Key.GetValueNames() -contains 'Path') { $Key.GetValueKind('Path') } else { 'ExpandString' }
            $Key.SetValue('Path', $Text, $kind)
        } else { $Key.DeleteValue('Path') }
        # Deletes a variable that nobody has, because that makes Windows tell new consoles about the change.
        # PowerShell 7 would make an empty one with $null.
        [Environment]::SetEnvironmentVariable("KRONIDAS_$([guid]::NewGuid())", [NullString]::Value, 'User')
    }

    function Add-ToPath {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
        try {
            $text = Get-PathText $key
            Set-PathText $key $(if ($text) { "$text;$folder" } else { $folder })
        } finally { $key.Close() }
    }

    function Remove-FromPath {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
        try {
            $parts = [Collections.Generic.List[string]](Get-PathText $key).Split(';')
            $last = $parts.LastIndexOf($folder)
            if ($last -ge 0) {
                $parts.RemoveAt($last)
                Set-PathText $key ($parts -join ';')
            }
        } finally { $key.Close() }
    }

    function Uninstall-Kronidas {
        Clear-Leftovers
        if ((Get-Kind $folder) -ne 'ours') {
            Write-Host 'This script has not installed Kronidas here. Nothing changed.'
            return
        }
        $record = Read-Record $folder
        Assert-Closed $record.Files
        $record.Done = $false
        Write-Record $folder $record
        if ($record.PathAdded) { Remove-FromPath }
        if (Test-OurShortcut) { [IO.File]::Delete($shortcut) }
        # Windows keeps a folder where a console stands, but an empty one has nothing of Kronidas.
        try { Remove-Installed $folder } catch { if ((Get-Kind $folder) -ne 'empty') { throw } }
        Write-Host 'Kronidas is uninstalled.'
        Write-Host "Your settings stay in $env:APPDATA\kronidas\settings.toml and your session in $env:LOCALAPPDATA\kronidas\session.json."
        switch (Get-Kind $folder) {
            'empty' { Write-Host "$folder is empty and stays, because something is using it." }
            'other' { Write-Host "$folder still has files that this script did not put there." }
        }
    }

    # Methods do not work in this mode, so it comes before everything that calls one.
    $mode = $ExecutionContext.SessionState.LanguageMode
    if ($mode -ne 'FullLanguage') { throw "$(Get-FailureStart)PowerShell is in $mode mode here, which does not let this script work" }

    $work = $null
    $making = $false
    $placed = $false
    try {
        $system = if ($env:OS -ne 'Windows_NT') { [Environment]::OSVersion.Platform }
        if (!$system -and !$Uninstall) {
            # The one of the computer, also in a 32-bit or emulated PowerShell. Under emulation
            # PROCESSOR_ARCHITEW6432 is the architecture of the computer and PROCESSOR_ARCHITECTURE is that of
            # the process; the registry has the computer's own PROCESSOR_ARCHITECTURE.
            $key = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
            $processor = [Microsoft.Win32.Registry]::GetValue($key, 'PROCESSOR_ARCHITECTURE', '')
            if (!$processor) { $processor = $env:PROCESSOR_ARCHITECTURE }
            $under = [Microsoft.Win32.Registry]::GetValue($key, 'PROCESSOR_ARCHITEW6432', '')
            if (!$under) { $under = $env:PROCESSOR_ARCHITEW6432 }
            if ($under) { $processor = $under }
            if ($processor -eq 'AMD64') { $package = 'kronidas-windows-x64.zip' }
            elseif ($processor -eq 'ARM64') { $package = 'kronidas-windows-arm64.zip' }
            else { $system = "Windows $processor" }
        }
        if ($system) { throw "there is no package for $system. There is one for Windows x64, Windows ARM64 and Linux x86-64" }
        if (!$env:LOCALAPPDATA -or !$env:APPDATA) { throw 'LOCALAPPDATA or APPDATA is empty' }
        if ($Uninstall) { Uninstall-Kronidas; return }

        Assert-NoScoop
        Clear-Leftovers
        Assert-OnlyOurs $folder
        $hadShortcut = Test-Path -LiteralPath $shortcut
        if ($hadShortcut -and !(Test-OurShortcut)) { Stop-NotOurs $shortcut }

        if ($env:KRONIDAS_INSTALL_FROM) {
            $from = $env:KRONIDAS_INSTALL_FROM.TrimEnd('/')
            $version = $from.Split('/')[-1] -creplace '^v'
            Write-Host "Taking the packages from $from"
        } else {
            $version = Get-LatestVersion
            $from = "$site/download/v$version"
        }
        $work = [IO.Path]::Combine([IO.Path]::GetTempPath(), "kronidas-$([guid]::NewGuid())")
        $null = [IO.Directory]::CreateDirectory($work)
        Get-Download "$from/SHA256SUMS.txt" "$work\SHA256SUMS.txt"
        $sums = @([IO.File]::ReadAllLines("$work\SHA256SUMS.txt") -cmatch ('^[0-9a-f]{64} [ *]' + [regex]::Escape($package) + '$'))
        if ($sums.Count -ne 1) {
            if ($package -eq 'kronidas-windows-arm64.zip' -and $sums.Count -eq 0) {
                throw "this release has no package for Windows ARM64 ($package)"
            }
            throw "SHA256SUMS.txt does not have one sum for $package"
        }
        $sum = $sums[0].Substring(0, 64)

        $installed = if ((Get-Kind $folder) -eq 'ours') { Read-Record $folder }
        if ($installed.Sum -eq $sum -and (Test-Finished)) {
            Write-Host "Kronidas $($installed.Version) is already installed in $folder. Nothing changed."
            return
        }
        Assert-Closed $installed.Files

        Get-Download "$from/$package" "$work\$package"
        if ((Get-FileHash -LiteralPath "$work\$package").Hash -ne $sum) { throw "the sum of $package is not the one in SHA256SUMS.txt" }
        $making = $true
        $null = [IO.Directory]::CreateDirectory($new)
        $record = @{ Version = $version; Sum = $sum; PathAdded = $false; Files = @(); Done = $false }
        Write-Record $new $record
        $record.Files = @(Expand-Package "$work\$package")
        # Written before PATH changes, so that an interrupted run does not forget who added the folder to it.
        $inPath = Test-InPath
        $record.PathAdded = $installed.PathAdded -or !$inPath
        Write-Record $new $record

        try {
            if ((Get-Kind $folder) -ne 'absent') { Move-Folder $folder $old }
            Move-Folder $new $folder
            $placed = $true
        } finally { # Ctrl+C skips every catch
            if ((Get-Kind $folder) -eq 'absent' -and (Get-Kind $old) -ne 'absent') { Move-Folder $old $folder }
        }

        Write-Shortcut
        if (!$inPath) { Add-ToPath }
        $record.Done = $true
        Write-Record $folder $record
        Clear-Leftovers

        Write-Host "Kronidas $version is installed in $folder."
        Write-Host 'Start it from the Start menu, or with kronidas in a new console.'
        $added = @(if (!$hadShortcut) { "the shortcut $shortcut" }) + @(if (!$inPath) { 'that folder at the end of your PATH' })
        if ($added) { Write-Host "It added $($added -join ' and ')." }
        Write-Host 'It is not signed: Smart App Control, where it is on, can block it.'
    } catch {
        $reason = Get-Reason $_
        if ($placed) { throw "Kronidas $version is in $folder but not finished ($reason). Run the same line again." }
        throw "$(Get-FailureStart)$reason"
    } finally {
        foreach ($path in @(if ($work) { $work }) + @(if ($making -and !$placed) { $new })) {
            try { [IO.Directory]::Delete($path, $true) } catch { } # nothing uses what stays, and the next run deletes Kronidas.new
        }
    }
} @args
