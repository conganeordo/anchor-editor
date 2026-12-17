param([string]$Source = "$PSScriptRoot/../../../anchor-orbit/art/Orbit.anchor.json",
      [Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference = 'Stop'
$cli = if ($env:ANCHOR_CLI) { $env:ANCHOR_CLI } else { 'anchor-runtime' }
function Invoke-AnchorOperation($Action,$File,$Payload,$Options=@()) {
    $response = $Payload | ConvertTo-Json -Compress -Depth 10 | & $cli $Action $File --stdin @Options
    if ($LASTEXITCODE) {throw "$response"}
    return $response | ConvertFrom-Json
}
$info = Invoke-AnchorOperation inspect $Source @{clip='idle'}
$wrist = $info.pins | Where-Object name -eq '右腕'
$arm = $info.layers | Where-Object name -eq '右臂 · 柔性'
if ($null -eq $wrist.id -or $null -eq $arm.id) {throw 'Missing rig'}
$x,$y = $wrist.position
$batch = @{version=$info.version;ops=@(
    @{op='derive';name='wave';clip='idle';length=24}
    @{op='pin';clip='wave';id=$wrist.id;frame=0;position=@($x,$y)}
    @{op='pin';clip='wave';id=$wrist.id;frame=12;position=@(($x-36),($y-90))}
    @{op='pin';clip='wave';id=$wrist.id;frame=24;position=@($x,$y)}
    @{op='order';clip='wave';frame=0;value=(@($info.order | Where-Object {$_ -ne $arm.id}) + $arm.id)}
)}
Invoke-AnchorOperation apply $Source $batch @('--dry-run') | Out-Null
Invoke-AnchorOperation apply $Source $batch @('--out',$Destination) | Out-Null
$check = Invoke-AnchorOperation validate $Destination @{}
if ($check.loop_differences | Where-Object clip -eq 'wave') {throw 'Loop drift'}
Invoke-AnchorOperation preview $Destination @{clip='wave';frames=@(0,12,24)} @('--out',"$Destination.png")
