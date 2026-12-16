param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (!$Godot) {
    $Godot = 'D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe'
    if (!(Test-Path $Godot)) { $Godot = 'godot' }
}
$env:APPDATA = "$PSScriptRoot\.local"
New-Item -Type Directory -Path $env:APPDATA -Force | Out-Null
$ErrorActionPreference = 'Continue'
$output = & $Godot --headless --path . --quit-after 200 -- --test 2>&1
$output
if ($LASTEXITCODE -or ($output -match 'ERROR:') -or !($output -match 'ANCHOR TEST true')) { throw "Anchor regression failure" }

# Independent regression programs run in fresh processes. A script load error
# can leave Godot with exit code 0, so also require a positive completion marker.
foreach ($case in @('motion_regression','limbs','workflow','project_safety','transform','dope_sheet','curves','clips','variants','bindings','startup','handles')) {
    $report = & $Godot --headless --path . --script "res://tests/$case.gd" 2>&1
    $report
    if ($LASTEXITCODE -or ($report -match 'ERROR:|^FAIL ') -or !($report -match '^PASS ')) {
        throw "Regression failed: $case"
    }
}
