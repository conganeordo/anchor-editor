param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (!$Godot) {
    $Godot = 'D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe'
    if (!(Test-Path $Godot)) { $Godot = 'godot' }
}
$env:APPDATA = "$PSScriptRoot\.local"
$Python = ".local/psd/Scripts/python.exe"
if (!(Test-Path $Python)) { throw 'Run setup-psd.ps1 first.' }
function Confirm-AnchorResult {
    if ($LASTEXITCODE -ne 0) { throw "Command failed with exit code $LASTEXITCODE" }
}
& ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=440:duration=1" .local/guide.mp3
Confirm-AnchorResult
& "$PSScriptRoot/test.ps1" -Godot $Godot
& $Python tools/validate.py
Confirm-AnchorResult
& cargo test --release --locked
Confirm-AnchorResult
& cargo run --release --locked -- .local/demo.motion.json .local/rust.png 24
Confirm-AnchorResult
& $Godot --audio-driver Dummy --path . -- --compare
Confirm-AnchorResult
& $Python tools/compare.py
Confirm-AnchorResult
$workflow = & $Godot --audio-driver Dummy --path . --quit-after 5000 --script res://tests/workflow.gd -- --export-workflow 2>&1
$workflow
if ($LASTEXITCODE -or ($workflow -match 'ERROR:|^FAIL ') -or !($workflow -match 'PASS lamp input workflow')) {
    throw "Graphical workflow regression"
}
$exports = & $Godot --audio-driver Dummy --path . --quit-after 2500 --script res://tests/export.gd 2>&1
$exports
if ($LASTEXITCODE -or ($exports -match 'ERROR:|^FAIL ') -or !($exports -match 'PASS range')) {
    throw "Range export regression"
}
& $Python tools/check_exports.py
Confirm-AnchorResult
& $Godot --headless --path . --script tests/playback.gd
Confirm-AnchorResult
& $Godot --headless --path . --script bench.gd
Confirm-AnchorResult
Write-Output 'Anchor verification complete.'
