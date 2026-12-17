function Resolve-AnchorGodot {
    param([string]$Executable, [switch]$Console)
    $names = if ($Executable) { @($Executable) } else { @('godot4','godot') }
    foreach ($name in $names) {
        $bin = Get-Command -Name $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$bin) { continue }
        $path = $bin.Source
        if ($Console -and $path -match '\.exe$' -and $path -notmatch '_console\.exe$') {
            $cli = $path -replace '\.exe$', '_console.exe'
            if (Test-Path -LiteralPath $cli -PathType Leaf) { return $cli }
        }
        return $path
    }
    throw 'Godot 4.8 not found. Set GODOT to its executable or add godot4 or godot to PATH.'
}
