param(
  [string]$Root=''
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'

if([string]::IsNullOrWhiteSpace($Root)){
  $Root=Split-Path -Parent $MyInvocation.MyCommand.Path
}
$repoRoot=Split-Path -Parent $Root
$engineRoot=Join-Path $repoRoot 'match-engine-poc'
$goalCfgPath=Join-Path $engineRoot 'goal-macro.json'
$logPath=Join-Path $Root 'prematch-intro-last.json'
$lockPath=Join-Path $Root 'prematch-intro-running.lock'

try{
  Import-Module (Join-Path $engineRoot 'Sagi.MatchEngine.psm1') -Force
  if(-not (Test-Path -LiteralPath $goalCfgPath)){
    Copy-Item (Join-Path $engineRoot 'goal-macro.example.json') $goalCfgPath
  }

  $goal=Get-SagiGoalConfig -Path $goalCfgPath
  $started=[DateTime]::UtcNow

  [IO.File]::WriteAllText(
    $lockPath,
    ([pscustomobject]@{pid=$PID;startedAt=$started.ToString('o')}|ConvertTo-Json -Compress),
    [Text.Encoding]::UTF8
  )

  $result=Invoke-SagiPrematchFullIntro -GoalConfig $goal
  $out=[pscustomobject]@{
    ok=[bool]$result.ok
    command='SAGI.PREMATCH.FULL_INTRO'
    startedAt=$started.ToString('o')
    finishedAt=[DateTime]::UtcNow.ToString('o')
    durationMs=[int]([DateTime]::UtcNow-$started).TotalMilliseconds
    result=$result
  }
  [IO.File]::WriteAllText($logPath,($out|ConvertTo-Json -Depth 30 -Compress),[Text.Encoding]::UTF8)
  exit 0
}catch{
  $out=[pscustomobject]@{
    ok=$false
    command='SAGI.PREMATCH.FULL_INTRO'
    finishedAt=[DateTime]::UtcNow.ToString('o')
    error=$_.Exception.Message
  }
  try{[IO.File]::WriteAllText($logPath,($out|ConvertTo-Json -Depth 20 -Compress),[Text.Encoding]::UTF8)}catch{}
  exit 1
}finally{
  try{Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue}catch{}
}
