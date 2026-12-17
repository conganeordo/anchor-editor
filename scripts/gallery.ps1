# Prepare a standalone Godot project without the editor, Rust, or Python.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root '.local/AnchorGallery'
New-Item -ItemType Directory -Force -Path "$dest/samples", "$dest/addons" | Out-Null
Copy-Item -LiteralPath "$root/addons/anchor" -Destination "$dest/addons" -Recurse -Force
foreach ($asset in 'spider','chest','flag') {
    Copy-Item -LiteralPath "$root/examples/gallery/$asset.anchor.json" -Destination "$dest/samples"
}
foreach ($file in 'gallery.gd','gallery.tscn') {
    Copy-Item -LiteralPath "$root/examples/player/$file" -Destination $dest
}
(Get-Content -LiteralPath "$root/examples/player/project.godot") -replace 'res://view.tscn','res://gallery.tscn' |
    Set-Content -LiteralPath "$dest/project.godot" -Encoding Ascii
