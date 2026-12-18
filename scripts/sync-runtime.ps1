param([string]$Source = (Join-Path $PSScriptRoot '../../anchor-godot'))
$ErrorActionPreference = 'Stop'
$dest = Join-Path $PSScriptRoot '../addons/anchor'
$runtime = Join-Path $Source 'addons/anchor'
if (!(Test-Path -LiteralPath (Join-Path $runtime 'playback/anchor_player.gd') -PathType Leaf)) {
    throw 'Clone anchor-godot beside anchor-editor, or specify -Source.'
}
if (Test-Path -LiteralPath (Join-Path $dest '.git')) { throw 'Refusing to overwrite a repository.' }
New-Item -ItemType Directory -Force -Path $dest | Out-Null
& (Join-Path $Source 'scripts/build-native.ps1')
$root = (Resolve-Path -LiteralPath $runtime).Path
foreach ($file in (Get-ChildItem -LiteralPath $root -File -Recurse | Where-Object { $_.Extension -in '.gd','.gdextension','.so','.dll','.dylib' })) {
    $target = Join-Path $dest $file.FullName.Substring($root.Length + 1)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    if ((Test-Path -LiteralPath $target) -and
        (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
    Copy-Item -LiteralPath $file.FullName -Destination $target
}
Copy-Item -LiteralPath (Join-Path $Source 'LICENSE') -Destination $dest
