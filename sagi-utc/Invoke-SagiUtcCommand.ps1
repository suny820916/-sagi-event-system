param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('SAGI.GOAL.REPLAY.HOME','SAGI.GOAL.REPLAY.AWAY')]
  [string]$Command,
  [switch]$DryRun
)

$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot=Split-Path -Parent $root
$engineRoot=Join-Path $repoRoot 'match-engine-poc'
$companionRoot=Join-Path $repoRoot 'companion-poc'

Import-Module (Join-Path $engineRoot 'Sagi.MatchEngine.psm1') -Force
Import-Module (Join-Path $companionRoot 'Sagi.Companion.psm1') -Force

$goalCfgPath=Join-Path $engineRoot 'goal-macro.json'
if(-not (Test-Path $goalCfgPath)){Copy-Item (Join-Path $engineRoot 'goal-macro.example.json') $goalCfgPath}
$companionCfgPath=Join-Path $companionRoot 'config.json'
if(-not (Test-Path $companionCfgPath)){Copy-Item (Join-Path $companionRoot 'config.example.json') $companionCfgPath}

$goal=Get-SagiGoalConfig -Path $goalCfgPath
$companion=Get-SagiCompanionConfig -Path $companionCfgPath

Write-Host ''
Write-Host 'SAGI UTC -> MATCH ENGINE' -ForegroundColor Cyan
Write-Host ('Command : '+$Command) -ForegroundColor White
Write-Host ('Mode    : '+$(if($DryRun){'DRY RUN'}else{'LIVE'})) -ForegroundColor $(if($DryRun){'Yellow'}else{'Green'})

$result=Invoke-SagiSemanticCommand -Command $Command -GoalConfig $goal -CompanionConfig $companion -DryRun:$DryRun
$result | ConvertTo-Json -Depth 30
if(-not $result.ok){exit 2}
