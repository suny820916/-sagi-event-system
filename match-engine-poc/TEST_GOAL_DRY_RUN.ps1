$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'Sagi.MatchEngine.psm1') -Force
Import-Module (Join-Path $root '..\companion-poc\Sagi.Companion.psm1') -Force

$goalCfgPath=Join-Path $root 'goal-macro.json'
if (-not (Test-Path $goalCfgPath)) { Copy-Item (Join-Path $root 'goal-macro.example.json') $goalCfgPath }
$companionCfgPath=Join-Path $root '..\companion-poc\config.json'
if (-not (Test-Path $companionCfgPath)) { Copy-Item (Join-Path $root '..\companion-poc\config.example.json') $companionCfgPath }

$g=Get-SagiGoalConfig -Path $goalCfgPath
$c=Get-SagiCompanionConfig -Path $companionCfgPath

Invoke-SagiSemanticCommand -Command 'SAGI.GOAL.REPLAY.HOME' -GoalConfig $g -CompanionConfig $c -DryRun | ConvertTo-Json -Depth 30
