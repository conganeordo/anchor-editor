param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
$env:PYTHONUTF8 = '1'
Set-Location (Split-Path -Parent $PSScriptRoot)
. "$PSScriptRoot/godot.ps1"
$Godot = Resolve-AnchorGodot $Godot -Console
$env:APPDATA = "$PWD\.local"
$Python = ".local/psd/Scripts/python.exe"
if (!(Test-Path $Python)) { throw 'Run setup-psd.ps1 first.' }
function Confirm-AnchorResult {
    if ($LASTEXITCODE -ne 0) { throw "Command failed with exit code $LASTEXITCODE" }
}
& ffmpeg -loglevel error -y -f lavfi -i "sine=frequency=440:duration=1" .local/guide.mp3
Confirm-AnchorResult
& "$PSScriptRoot/test.ps1" -Godot $Godot
& cargo test --manifest-path ../anchor-rust/Cargo.toml --quiet --release --locked
Confirm-AnchorResult
& cargo run --manifest-path ../anchor-rust/Cargo.toml --quiet --release --locked -- .local/demo.motion.json .local/rust.png 24
Confirm-AnchorResult
& $Godot --audio-driver Dummy --path . -- --compare
Confirm-AnchorResult
& $Python tools/compare.py
Confirm-AnchorResult
foreach ($case in 'integration/ui_replay', 'editor/clips', 'editor/curves', 'editor/variants', 'editor/handles', 'editor/startup', 'editor/workspace', 'editor/direction', 'editor/pin_workflow', 'editor/reference', 'editor/attachment', 'editor/surfaces','editor/interfaces','editor/creative', 'editor/contacts', 'editor/hinged_case', 'integration/delivery', 'integration/travel') {
    $ui = & $Godot --audio-driver Dummy --path . --quit-after 900 --script "res://tests/$case.gd" 2>&1
    $ui
    if ($LASTEXITCODE -or ($ui -match 'ERROR:|^FAIL ') -or !($ui -match '^PASS ')) {
        throw "Graphical regression: $case"
    }
}
$workflow = & $Godot --audio-driver Dummy --path . --quit-after 5000 --script res://tests/integration/workflow.gd -- --export-workflow 2>&1
$workflow
if ($LASTEXITCODE -or ($workflow -match 'ERROR:|^FAIL ') -or !($workflow -match 'PASS lamp input workflow')) {
    throw "Graphical workflow regression"
}
$steps = & $Godot --headless --path . --quit-after 500 --script res://examples/steps/create.gd 2>&1
$steps
if ($LASTEXITCODE -or ($steps -match 'ERROR:|^FAIL ') -or !($steps -match 'PASS two editable clips')) {
    throw "Steps generation failed"
}
$edit = & $Godot --audio-driver Dummy --path . --quit-after 1000 --script res://tests/integration/steps.gd -- --template res://.local/workflow/Steps.anchor.json 2>&1
$edit
if ($LASTEXITCODE -or ($edit -match 'ERROR:|^FAIL ') -or !($edit -match 'PASS modify Steps')) {
    throw "Steps editing failed"
}
$exports = & $Godot --audio-driver Dummy --path . --quit-after 2500 --script res://tests/integration/export.gd 2>&1
$exports
if ($LASTEXITCODE -or ($exports -match 'ERROR:|^FAIL ') -or !($exports -match 'PASS range')) {
    throw "Range export regression"
}
$fixtures = & $Godot --headless --path . --quit-after 500 --script tests/integration/parity.gd 2>&1
$fixtures
if ($LASTEXITCODE -or ($fixtures -match 'ERROR:|^FAIL ') -or !($fixtures -match 'PASS cross-runtime fixtures')) {
    throw 'Fixture generation failed'
}
& $Python tools/validate.py
Confirm-AnchorResult
function Compare-AnchorClip($Source, $Motion) {
    & cargo run --manifest-path ../anchor-rust/Cargo.toml --quiet --release --locked --example compare -- $Source $Motion
    Confirm-AnchorResult
}
Compare-AnchorClip .local/workflow/travel/jump.anchor.json .local/workflow/travel/jump.motion.json
Compare-AnchorClip .local/workflow/deformation.anchor.json .local/workflow/deformation.motion.json
Compare-AnchorClip .local/workflow/secondary.anchor.json .local/workflow/secondary.motion.json
Compare-AnchorClip .local/workflow/hose.anchor.json .local/workflow/hose.motion.json
Compare-AnchorClip .local/workflow/case.anchor.json .local/workflow/case.motion.json
Compare-AnchorClip .local/demo.anchor.json .local/demo.motion.json
$lamp = Join-Path '.local/workflow' (([string][char]0x5DE5)+[char]0x4F5C+[char]0x706F+'.anchor.json')
Compare-AnchorClip .local/workflow/Steps.anchor.json .local/workflow/Left.motion.json
Compare-AnchorClip .local/workflow/Steps.anchor.json .local/workflow/Right.motion.json
Compare-AnchorClip $lamp .local/workflow/lamp.motion.json
foreach ($mode in 0..2) {
    foreach ($clip in 'network', 'fold') {
        Compare-AnchorClip ".local/parity/$mode.anchor.json" ".local/parity/$mode-$clip.motion.json"
    }
}
& $Python tools/check_exports.py
Confirm-AnchorResult
Copy-Item -LiteralPath $lamp -Destination .local/workflow/lamp.anchor.json
& $Python tools/player_bundle.py
Confirm-AnchorResult
$gallery = & $Godot --headless --path .local/GodotPlayer --quit-after 600 res://gallery.tscn -- --trace 2>&1
$gallery
if ($LASTEXITCODE -or ($gallery -match 'ERROR:|^FAIL ') -or !($gallery -match 'PASS gallery transitions')) {
    throw "Gallery playback failed"
}
& cargo run --manifest-path ../anchor-rust/Cargo.toml --quiet --release --locked --example transitions -- .local/GodotPlayer
Confirm-AnchorResult
$player = & $Godot --headless --path .local/GodotPlayer --quit-after 200 -- --check 2>&1
$player
if ($LASTEXITCODE -or ($player -match 'ERROR:|^FAIL ') -or !($player -match 'PASS isolated Godot player')) {
    throw "Isolated player project failed"
}
$raster = & $Godot --audio-driver Dummy --path .local/GodotPlayer --quit-after 200 -- --snapshot 2>&1
$raster
if ($LASTEXITCODE -or ($raster -match 'ERROR:|^FAIL ') -or !($raster -match 'Godot render comparison')) {
    throw "Godot render comparison failed"
}
$playback = & $Godot --headless --path . --quit-after 1200 --script tests/performance/playback.gd 2>&1
$playback
if ($LASTEXITCODE -or ($playback -match 'ERROR:|^FAIL ') -or !($playback -match 'PASS playback consistency')) {
    throw 'Playback regression'
}
& $Godot --headless --path . --script tests/performance/bench.gd
Confirm-AnchorResult
Write-Output 'Anchor verification complete.'
