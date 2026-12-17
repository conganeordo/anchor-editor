param(
    [string]$Engine = 'D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe',
    [string]$Directory = ''
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$Engine = (Resolve-Path -LiteralPath $Engine).Path
if (!$Directory) { $Directory = Join-Path 'build' ("preview-" + (git rev-parse --short HEAD)) }
if (Test-Path -LiteralPath $Directory) { throw 'Output exists. Supply a new -Directory.' }
if (git status --porcelain) { throw 'Commit local edits before packaging.' }
$Python = '.local/psd/Scripts/python.exe'
if (!(Test-Path $Python)) { throw 'Run setup-psd.ps1 first.' }
$Console = $Engine -replace '\.exe$', '_console.exe'
if (!(Test-Path -LiteralPath $Console)) { $Console = $Engine }
$env:APPDATA = "$PWD\.local"
$log = Join-Path $env:APPDATA 'verified.txt'
& "$PSScriptRoot/verify.ps1" -Godot $Console | Tee-Object -FilePath $log
if ($LASTEXITCODE -or !(Select-String -Quiet -LiteralPath $log -Pattern '^Anchor verification complete')) { throw 'Verification failed.' }
& $Python tools/package.py $Engine $Directory --log $log
if ($LASTEXITCODE -ne 0) { throw 'Packaging failed.' }
