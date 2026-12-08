$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host ''
Write-Host 'SAGI UTC · HOME GOAL REPLAY · LIVE' -ForegroundColor Cyan
Write-Host 'This invokes MATCH ENGINE semantic command SAGI.GOAL.REPLAY.HOME' -ForegroundColor Yellow
$confirm=Read-Host 'Type GOAL to continue'
if($confirm -ne 'GOAL'){throw 'Cancelled'}
& (Join-Path $root 'Invoke-SagiUtcCommand.ps1') -Command 'SAGI.GOAL.REPLAY.HOME'
