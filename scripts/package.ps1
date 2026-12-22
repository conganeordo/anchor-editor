param(
    [string]$Engine = $env:GODOT,
    [string]$Directory = ''
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
. "$PSScriptRoot/godot.ps1"
$Engine = Resolve-AnchorGodot $Engine
if (!$Directory) { $Directory = Join-Path 'build' ("release-" + (git rev-parse --short HEAD)) }
if (Test-Path -LiteralPath $Directory) { throw 'Output exists. Supply a new -Directory.' }
if (git status --porcelain) { throw 'Commit editor edits before packaging.' }
$Python = '.local/psd/Scripts/python.exe'
if (!(Test-Path $Python)) { throw 'Run setup-psd.ps1 first.' }
$env:APPDATA = "$PWD\.local"
$log = Join-Path $env:APPDATA 'verified.txt'
& "$PSScriptRoot/verify.ps1" -Godot $Engine | Tee-Object -FilePath $log
if ($LASTEXITCODE -or !(Select-String -Quiet -LiteralPath $log -Pattern '^Anchor verification complete')) { throw 'Verification failed.' }
& $Python tools/package.py $Engine $Directory --log $log
if ($LASTEXITCODE -ne 0) { throw 'Packaging failed.' }
