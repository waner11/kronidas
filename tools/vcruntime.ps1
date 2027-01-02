# Puts beside the programs in FOLDER the files of Microsoft's Visual C++ runtime that they import, taken
# unchanged from Visual Studio. Fails if one is missing, is a preview or is not signed by Microsoft.
# usage: tools/vcruntime.ps1 FOLDER [-Arch x64|arm64] [VISUAL_STUDIO]
param(
    [Parameter(Mandatory)][string]$Folder,
    [ValidateSet('x64', 'arm64')][string]$Arch = 'x64',
    [string]$VisualStudio
)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Folder -PathType Container)) { throw "$Folder is not a folder" }
if (!$VisualStudio) {
    # Without -prerelease, vswhere leaves out the previews of Visual Studio.
    $component = if ($Arch -eq 'arm64') { 'Microsoft.VisualStudio.Component.VC.Tools.ARM64' } else { 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64' }
    $VisualStudio = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires $component -property installationPath
    if (!$VisualStudio) { throw "no Visual Studio with the C++ tools for $Arch" }
}
# There can be several versions. This is the one that goes with the libraries the program is linked with.
$version = (Get-Content "$VisualStudio\VC\Auxiliary\Build\Microsoft.VCRedistVersion.default.txt" -TotalCount 1).Trim()
$redist = "$VisualStudio\VC\Redist\MSVC"
$source = @(Get-Item "$redist\$version\$Arch\Microsoft.VC*.CRT" -ErrorAction Ignore)
if ($source.Count -ne 1) { throw "expected one $Arch runtime folder of $version in $redist, found $($source.Count); it has $((Get-ChildItem $redist).Name)" }
$added = @()
do {
    $programs = Get-ChildItem $Folder -File | Where-Object Extension -in '.exe', '.dll'
    $imports = & llvm-readobj --coff-imports $programs.FullName
    if ($LASTEXITCODE) { throw 'llvm-readobj could not read the imports' }
    $names = $imports | Select-String '^\s*Name: ((?:vcruntime|msvcp|concrt|vccorlib|vcomp|vcamp|mfcm?|atl)\d.*\.dll)$' | ForEach-Object { $_.Matches[0].Groups[1].Value.ToLower() }
    $missing = @($names | Sort-Object -Unique | Where-Object { !(Test-Path "$Folder\$_") })
    foreach ($name in $missing) {
        $file = "$source\$name"
        if (!(Test-Path $file)) { throw "$name is not in $source" }
        $info = (Get-Item $file).VersionInfo
        if ($info.IsPreRelease -or $info.IsDebug) { throw "$file is a preview or debug version" }
        $signature = Get-AuthenticodeSignature $file
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '(^|, )O=Microsoft Corporation(,|$)') {
            throw "$file is not signed by Microsoft: $($signature.Status), $($signature.SignerCertificate.Subject)"
        }
        Copy-Item $file $Folder
        $added += $name
        "$name $($info.FileVersion) from $file"
    }
} while ($missing)
if ($added -notcontains 'vcruntime140.dll') { throw 'vcruntime140.dll was not added: no program there imports it, or the folder already had one' }
