param([string]$Source = (Join-Path $PSScriptRoot '../../anchor-godot'))
$ErrorActionPreference = 'Stop'
$dest = Join-Path $PSScriptRoot '../addons/anchor'
if (!(Test-Path -LiteralPath (Join-Path $Source 'anchor_player.gd') -PathType Leaf)) {
    throw 'Clone anchor-godot beside anchor-editor, or specify -Source.'
}
if (Test-Path -LiteralPath (Join-Path $dest '.git')) { throw 'Refusing to overwrite a repository.' }
New-Item -ItemType Directory -Force -Path $dest | Out-Null
# Only copy runtime sources. No Git metadata or build products.
foreach ($file in (Get-ChildItem -LiteralPath $Source -Filter '*.gd' -File)) {
    $target = Join-Path $dest $file.Name
    if ((Test-Path -LiteralPath $target) -and
        (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
    Copy-Item -LiteralPath $file.FullName -Destination $target
}
Copy-Item -LiteralPath (Join-Path $Source 'LICENSE') -Destination $dest
