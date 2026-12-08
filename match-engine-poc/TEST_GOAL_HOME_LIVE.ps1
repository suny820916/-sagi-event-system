param(
  [string]$PlayerName='测试球员',
  [string]$PlayerNumber='9',
  [string]$PlayerPhoto=''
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

Write-Host ''
Write-Host 'SAGI GOAL MACRO V1 - HOME' -ForegroundColor Cyan
Write-Host 'This will increment the real match score by 1.' -ForegroundColor Yellow
$confirm=Read-Host 'Type GOAL to continue'
if ($confirm -ne 'GOAL') { throw 'Cancelled' }

$r=Invoke-SagiGoalMacro -GoalConfig $g -CompanionConfig $c -Side HOME -PlayerName $PlayerName -PlayerNumber $PlayerNumber -PlayerPhoto $PlayerPhoto
$r | ConvertTo-Json -Depth 30
if (-not $r.ok) { exit 2 }
