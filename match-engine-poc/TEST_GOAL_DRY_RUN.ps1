param(
  [ValidateSet('HOME','AWAY')][string]$Side='HOME'
)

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
$r=Invoke-SagiGoalMacro -GoalConfig $g -CompanionConfig $c -Side $Side -PlayerName '测试球员' -PlayerNumber '9' -DryRun
$r | ConvertTo-Json -Depth 20
