param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
. "$PSScriptRoot/godot.ps1"
$Godot = Resolve-AnchorGodot $Godot -Console
& "$PSScriptRoot/sync-runtime.ps1"
$env:APPDATA = "$PWD\.local"
New-Item -Type Directory -Path $env:APPDATA -Force | Out-Null
$ErrorActionPreference = 'Continue'
$output = & $Godot --headless --path . --quit-after 200 -- --test 2>&1
$output
if ($LASTEXITCODE -or ($output -match 'ERROR:') -or !($output -match 'ANCHOR TEST true')) { throw "Anchor regression failure" }

# Independent regression programs run in fresh processes. A script load error
# can leave Godot with exit code 0, so also require a positive completion marker.
foreach ($case in @('core/motion_regression','core/mesh_cache','core/limbs','integration/workflow','core/project_safety','editor/transform','editor/dope_sheet','editor/curves','editor/clips','editor/variants','editor/bindings','editor/startup','editor/reference','editor/attachment','editor/surfaces','editor/interfaces','editor/deformation','editor/creative','editor/contacts','editor/hinged_case','editor/handles','editor/rigid_drag','editor/author')) {
    $report = & $Godot --headless --path . --script "res://tests/$case.gd" 2>&1
    $report
    if ($LASTEXITCODE -or ($report -match 'ERROR:|^FAIL ') -or !($report -match '^PASS ')) {
        throw "Regression failed: $case"
    }
}
