$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'Sagi.MatchEngine.psm1') -Force

$state=[pscustomobject]@{
  home='HOME TEAM'; away='AWAY TEAM'; homeScore=1; awayScore=2; scoreboardVisible=$true;
  clock=[pscustomobject]@{baseSeconds=1234;running=$false;startedAt=$null;period='1H'};
  eventLog=@()
}

$h=Set-SagiGoalFact -State $state -Side HOME
if ([int]$h.homeScore -ne 2 -or [int]$h.awayScore -ne 2) { throw 'HOME goal fact failed' }
if ([int]$state.homeScore -ne 1) { throw 'Input state mutated' }

$a=Set-SagiGoalFact -State $state -Side AWAY
if ([int]$a.homeScore -ne 1 -or [int]$a.awayScore -ne 3) { throw 'AWAY goal fact failed' }

$e=New-SagiGoalEvent -Side HOME -State $h -PlayerName 'Player 9' -PlayerNumber '9'
if ($e.type -ne 'GOAL' -or $e.side -ne 'HOME' -or $e.player.name -ne 'Player 9') { throw 'Goal event failed' }

Write-Host 'MATCH ENGINE SELF TEST PASS' -ForegroundColor Green
