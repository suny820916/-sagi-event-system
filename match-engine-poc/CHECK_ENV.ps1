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
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' SAGI MATCH ENGINE · GOAL V1 ENV CHECK' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

$bridge=Resolve-SagiBridge -Config $g
$state=Get-SagiMatchday -BridgeBaseUrl $bridge
$health=Test-SagiCompanionHealth -Config $c

Write-Host ('Bridge          : ' + $bridge) -ForegroundColor Green
Write-Host ('Companion       : ' + $(if($health.companionReachable){'OK'}else{'UNREACHABLE'})) -ForegroundColor $(if($health.companionReachable){'Green'}else{'Yellow'})
Write-Host ('Companion vMix  : ' + $(if($health.vmixConnectionGood){'OK'}else{'NOT OK'})) -ForegroundColor $(if($health.vmixConnectionGood){'Green'}else{'Yellow'})
Write-Host ('vMix API 8088   : ' + $(if($health.vmixDirectReachable){'OK'}else{'UNREACHABLE'})) -ForegroundColor $(if($health.vmixDirectReachable){'Green'}else{'Red'})

if ($null -eq $state) {
  Write-Host 'Matchday state   : EMPTY' -ForegroundColor Red
  throw 'No current matchday state. Load/open the current match in SAGI BROADCAST first.'
}

$homeName=if($state.home){[string]$state.home}elseif($state.homeShort){[string]$state.homeShort}else{'HOME'}
$awayName=if($state.away){[string]$state.away}elseif($state.awayShort){[string]$state.awayShort}else{'AWAY'}
$hs=0;$as=0
try{$hs=[int]$state.homeScore}catch{}
try{$as=[int]$state.awayScore}catch{}

Write-Host ('Match           : ' + $homeName + '  VS  ' + $awayName) -ForegroundColor White
Write-Host ('Current score   : ' + $hs + ':' + $as) -ForegroundColor Yellow
Write-Host ('Scoreboard      : ' + $(if($state.scoreboardVisible){'VISIBLE'}else{'HIDDEN'})) -ForegroundColor White
Write-Host ''
Write-Host 'ENV CHECK PASS - NO MATCH DATA WAS CHANGED' -ForegroundColor Green
