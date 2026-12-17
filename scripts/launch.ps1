param([string]$ProjectFile, [ValidateSet('Lamp','Steps')][string]$Sample, [switch]$Gallery)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $root 'runtime/Godot.exe'
if (!(Test-Path -LiteralPath $engine)) {
    . "$PSScriptRoot/godot.ps1"
    try {
        $engine = Resolve-AnchorGodot $env:GODOT
    } catch {
        if ($env:GODOT -or ![Environment]::UserInteractive) { throw }
        Add-Type -AssemblyName System.Windows.Forms
        $picker = New-Object System.Windows.Forms.OpenFileDialog
        $picker.Title = 'Select Godot 4.8 (set GODOT or PATH to skip this dialog)'
        $picker.Filter = 'Godot executable (*.exe)|*.exe'
        try {
            if ($picker.ShowDialog() -ne 'OK') { exit 0 }
            $engine = $picker.FileName
        } finally {
            $picker.Dispose()
        }
    }
    & "$PSScriptRoot/sync-runtime.ps1"
}
$arguments = @('--path', $root)
if ($Gallery) {
    & "$PSScriptRoot/gallery.ps1"
    $arguments = @('--path', (Join-Path $root '.local/AnchorGallery'))
} elseif ($Sample) {
    $file = Join-Path $root "samples/$Sample.anchor.json"
    if (!(Test-Path -LiteralPath $file)) { $file = Join-Path $root ".local/workflow/$Sample.anchor.json" }
    if (!(Test-Path -LiteralPath $file)) { throw 'Generate the sample with scripts/verify.ps1 first.' }
    $arguments += @('--','--template',$file)
} elseif ($ProjectFile) {
    $arguments += @('--','--open',$ProjectFile)
}
& $engine @arguments
