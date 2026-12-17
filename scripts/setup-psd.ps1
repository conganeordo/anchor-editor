$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)
if (!(Test-Path .local/psd/Scripts/python.exe)) { uv venv .local/psd }
uv pip install --link-mode copy --python .local/psd/Scripts/python.exe -r tools/requirements.txt
if ($LASTEXITCODE) { throw "PSD dependencies unavailable" }
& .local/psd/Scripts/python.exe tools/make_fixture.py
if ($LASTEXITCODE) { throw "PSD fixture failure" }
