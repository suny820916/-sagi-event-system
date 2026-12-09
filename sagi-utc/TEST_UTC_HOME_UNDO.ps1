$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
$baselinePath=Join-Path $root 'utc-home-test-baseline.json'
if(-not (Test-Path $baselinePath)){throw 'No UTC HOME test baseline found in this folder.'}

$baseline=[IO.File]::ReadAllText($baselinePath,[Text.Encoding]::UTF8)|ConvertFrom-Json
$apex='http://127.0.0.1:28190'

function Get-State(){
  $r=Invoke-WebRequest -UseBasicParsing -Uri ($apex+'/api/matchday') -Method GET -TimeoutSec 5
  return ([string]$r.Content|ConvertFrom-Json)
}

$current=Get-State
if([string]$current.fixtureKey -ne [string]$baseline.fixtureKey){
  throw 'UNDO BLOCKED: current fixture differs from the saved UTC HOME test fixture.'
}

$current.homeScore=[int]$baseline.homeScore
$current.awayScore=[int]$baseline.awayScore
$current.event=$null
$current.revision=[long]$current.revision+1
$current.commandId=([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,5))
$current.allowFixtureTakeover=$false
$current.updatedAt=[DateTime]::UtcNow.ToString('o')

$json=$current|ConvertTo-Json -Depth 100 -Compress
try{
  $null=Invoke-WebRequest -UseBasicParsing -Uri ($apex+'/api/matchday') -Method POST -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 5
}catch{
  $msg=''
  try{$msg+=[string]$_.ErrorDetails.Message}catch{}
  try{$msg+=' '+[string]$_.Exception.Message}catch{}
  if($msg -match '409|STALE_MATCHDAY_REVISION'){
    throw 'UNDO stopped safely on APEX revision conflict. No force retry.'
  }
  throw
}

$verify=Get-State
if([int]$verify.homeScore -ne [int]$baseline.homeScore -or [int]$verify.awayScore -ne [int]$baseline.awayScore){
  throw 'UNDO verification failed.'
}

Write-Host ''
Write-Host ('UTC HOME TEST UNDO PASS · RESTORED '+$verify.homeScore+':'+$verify.awayScore+' revision='+$verify.revision) -ForegroundColor Green
