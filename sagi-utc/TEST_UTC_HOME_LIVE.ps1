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
$bridge=Resolve-SagiBridge -Config $goal
$before=Get-SagiMatchday -BridgeBaseUrl $bridge
if($null -eq $before){throw 'No current APEX matchday state.'}

$baseline=[pscustomobject]@{
  fixtureKey=[string]$before.fixtureKey
  homeScore=[int]$before.homeScore
  awayScore=[int]$before.awayScore
  revision=[long]$before.revision
  savedAt=[DateTime]::UtcNow.ToString('o')
}
$baselinePath=Join-Path $root 'utc-home-test-baseline.json'
[IO.File]::WriteAllText($baselinePath,($baseline|ConvertTo-Json -Depth 10),[Text.Encoding]::UTF8)

Write-Host ''
Write-Host 'SAGI UTC · HOME GOAL REPLAY · LIVE' -ForegroundColor Cyan
Write-Host ('Baseline saved : '+$baseline.homeScore+':'+$baseline.awayScore+' revision='+$baseline.revision) -ForegroundColor Yellow
Write-Host 'Command        : SAGI.GOAL.REPLAY.HOME' -ForegroundColor White
Write-Host 'Expected       : Generate replay -> HOME +1 + GOAL animation -> play -> return' -ForegroundColor White
$confirm=Read-Host 'Type GOAL to continue'
if($confirm -ne 'GOAL'){throw 'Cancelled'}

$result=Invoke-SagiSemanticCommand -Command 'SAGI.GOAL.REPLAY.HOME' -GoalConfig $goal -CompanionConfig $companion
$result | ConvertTo-Json -Depth 30
if(-not $result.ok){exit 2}
