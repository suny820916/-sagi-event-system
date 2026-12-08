Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Copy-SagiJsonObject {
  param([Parameter(Mandatory=$true)]$Value)
  return (($Value | ConvertTo-Json -Depth 100 -Compress) | ConvertFrom-Json)
}

function Set-SagiProperty {
  param(
    [Parameter(Mandatory=$true)]$Object,
    [Parameter(Mandatory=$true)][string]$Name,
    [AllowNull()]$Value
  )
  $p = $Object.PSObject.Properties[$Name]
  if ($null -eq $p) {
    $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
  } else {
    $p.Value = $Value
  }
}

function Get-SagiGoalConfig {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)][string]$Path)

  if (-not (Test-Path -LiteralPath $Path)) {
    throw "Goal macro config not found: $Path"
  }
  $raw = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path), [Text.Encoding]::UTF8)
  $cfg = $raw | ConvertFrom-Json
  if ([string]$cfg.schema -ne 'SAGI_GOAL_MACRO_V1') {
    throw "Unsupported goal macro schema: $($cfg.schema)"
  }
  return $cfg
}

function Invoke-SagiJsonHttp {
  param(
    [Parameter(Mandatory=$true)][string]$Uri,
    [ValidateSet('GET','POST')][string]$Method='GET',
    $Body=$null,
    [int]$TimeoutMs=5000
  )
  $seconds=[Math]::Max(1,[Math]::Ceiling($TimeoutMs/1000.0))
  if ($Method -eq 'POST') {
    $json = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 100 -Compress }
    return Invoke-WebRequest -UseBasicParsing -Method POST -Uri $Uri -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec $seconds
  }
  return Invoke-WebRequest -UseBasicParsing -Method GET -Uri $Uri -TimeoutSec $seconds
}

function Invoke-SagiJsonHttpRetry {
  param(
    [Parameter(Mandatory=$true)][string]$Uri,
    [ValidateSet('GET','POST')][string]$Method='GET',
    $Body=$null,
    [int]$TimeoutMs=5000,
    [int]$Attempts=4
  )
  $last=$null
  for($i=1;$i -le $Attempts;$i++){
    try{
      return Invoke-SagiJsonHttp -Uri $Uri -Method $Method -Body $Body -TimeoutMs $TimeoutMs
    }catch{
      $last=$_
      if($i -lt $Attempts){Start-Sleep -Milliseconds (150*$i)}
    }
  }
  throw $last
}

function Resolve-SagiBridge {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$Config)

  foreach ($candidate in @($Config.bridgeCandidates)) {
    $base=([string]$candidate).TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($base)) { continue }
    try {
      $r=Invoke-SagiJsonHttpRetry -Uri ($base+'/api/matchday?goalProbe='+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) -Method GET -TimeoutMs 5000 -Attempts 4
      $h=$r.Content | ConvertFrom-Json
      if ($h.ok) { return $base }
    } catch {}
  }
  throw 'SAGI Bridge not found on 127.0.0.1:8100-8120. Start the stable BROADCAST Bridge first.'
}

function Get-SagiMatchday {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)][string]$BridgeBaseUrl)

  $r=Invoke-SagiJsonHttpRetry -Uri ($BridgeBaseUrl.TrimEnd('/')+'/api/matchday') -Method GET -TimeoutMs 5000 -Attempts 4
  $raw=[string]$r.Content
  if ([string]::IsNullOrWhiteSpace($raw) -or $raw.Trim() -eq 'null') {
    return $null
  }
  return ($raw | ConvertFrom-Json)
}

function Get-SagiRevision {
  param($State)
  try {
    $p=$State.PSObject.Properties['revision']
    if ($null -ne $p) { return [long]$p.Value }
  } catch {}
  return $null
}

function Test-SagiStaleRevisionError {
  param($ErrorRecord)
  $parts=@()
  try { $parts += [string]$ErrorRecord.ErrorDetails.Message } catch {}
  try { $parts += [string]$ErrorRecord.Exception.Message } catch {}
  return (($parts -join ' ') -match 'STALE_MATCHDAY_REVISION')
}

function Publish-SagiMatchday {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)]$State
  )

  # APEX LIVE contract:
  # - Bridge is SSOT.
  # - Every NEW match event uses current remote revision + 1.
  # - Every event gets a new commandId.
  # - HTTP 409 is a conflict: do not force or blind-retry; re-read Bridge and abort.
  $remote=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl
  if($null -eq $remote){ throw 'APEX matchday state is empty.' }

  $currentRevision=0
  try { $currentRevision=[long]$remote.revision } catch {}

  $desired=Copy-SagiJsonObject $State
  Set-SagiProperty -Object $desired -Name 'revision' -Value ($currentRevision+1)
  Set-SagiProperty -Object $desired -Name 'commandId' -Value ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,5))
  Set-SagiProperty -Object $desired -Name 'fixtureKey' -Value ([string]$remote.fixtureKey)
  Set-SagiProperty -Object $desired -Name 'allowFixtureTakeover' -Value $false
  Set-SagiProperty -Object $desired -Name 'updatedAt' -Value ([DateTime]::UtcNow.ToString('o'))

  try{
    $r=Invoke-SagiJsonHttp -Uri ($BridgeBaseUrl.TrimEnd('/')+'/api/matchday') -Method POST -Body $desired -TimeoutMs 5000
    $ack=$r.Content | ConvertFrom-Json
    if($ack.PSObject.Properties['ok'] -and -not $ack.ok){ throw ('APEX rejected matchday update: '+$r.Content) }
    return [pscustomobject]@{
      ok=$true
      revision=($currentRevision+1)
      commandId=[string]$desired.commandId
      response=$ack
    }
  }catch{
    $msg=''
    try{$msg+=' '+[string]$_.ErrorDetails.Message}catch{}
    try{$msg+=' '+[string]$_.Exception.Message}catch{}
    if($msg -match '409|STALE_MATCHDAY_REVISION'){
      $truth=$null
      try{$truth=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl}catch{}
      $rev=if($truth){[string]$truth.revision}else{'unknown'}
      throw ('APEX revision conflict (409). Bridge remains authority. Current Bridge revision='+$rev+'. No force retry was attempted.')
    }
    throw
  }
}

function Get-SagiClockText {
  param($State)
  try {
    $clock=$State.clock
    $sec=[double]$clock.baseSeconds
    if ($clock.running -and $clock.startedAt) {
      $started=[DateTimeOffset]::Parse([string]$clock.startedAt)
      $sec += ([DateTimeOffset]::UtcNow - $started).TotalSeconds
    }
    $whole=[Math]::Max(0,[Math]::Floor($sec))
    $m=[Math]::Floor($whole/60)
    $s=$whole%60
    return ('{0:D2}:{1:D2}' -f [int]$m,[int]$s)
  } catch {
    return '--:--'
  }
}

function New-SagiGoalEvent {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)]$State,
    [string]$PlayerId='',
    [string]$PlayerName='',
    [string]$PlayerNumber='',
    [string]$PlayerPosition='',
    [string]$PlayerPhoto=''
  )

  $team = if ($Side -eq 'HOME') {
    if ($State.home) {[string]$State.home} elseif ($State.homeShort) {[string]$State.homeShort} else {'HOME'}
  } else {
    if ($State.away) {[string]$State.away} elseif ($State.awayShort) {[string]$State.awayShort} else {'AWAY'}
  }

  if ([string]::IsNullOrWhiteSpace($PlayerName)) { $PlayerName=$team }

  return [pscustomobject][ordered]@{
    type='GOAL'
    side=$Side
    team=$team
    player=[pscustomobject][ordered]@{
      id=$PlayerId
      name=$PlayerName
      number=$PlayerNumber
      position=$PlayerPosition
      photo=$PlayerPhoto
    }
    at=Get-SagiClockText -State $State
  }
}

function Set-SagiGoalFact {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$State,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side
  )

  $next=Copy-SagiJsonObject $State
  $homeScoreValue=0; $awayScoreValue=0
  try { $homeScoreValue=[int]$next.homeScore } catch {}
  try { $awayScoreValue=[int]$next.awayScore } catch {}
  if ($Side -eq 'HOME') { $homeScoreValue++ } else { $awayScoreValue++ }

  Set-SagiProperty -Object $next -Name 'homeScore' -Value $homeScoreValue
  Set-SagiProperty -Object $next -Name 'awayScore' -Value $awayScoreValue
  Set-SagiProperty -Object $next -Name 'scoreboardVisible' -Value $true
  Set-SagiProperty -Object $next -Name 'overlayVisible' -Value $true
  Set-SagiProperty -Object $next -Name 'event' -Value $null
  return $next
}

function Add-SagiGoalEventLog {
  param($State,$Event,$BeforeState)
  $next=Copy-SagiJsonObject $State
  $list=@()
  try { if ($null -ne $next.eventLog) { $list=@($next.eventLog) } } catch {}
  $item=[pscustomobject][ordered]@{
    id='mev_'+[Guid]::NewGuid().ToString('N')
    createdAt=[DateTime]::UtcNow.ToString('o')
    event=$Event
    beforeHomeScore=([int]$BeforeState.homeScore)
    beforeAwayScore=([int]$BeforeState.awayScore)
  }
  $merged=@($item)+@($list)
  if ($merged.Count -gt 40) { $merged=@($merged | Select-Object -First 40) }
  Set-SagiProperty -Object $next -Name 'eventLog' -Value $merged
  return $next
}

function Enter-SagiGoalLock {
  param([int]$TimeoutMs=100)
  $root=Join-Path $env:LOCALAPPDATA 'SAGI\MatchEnginePOC'
  New-Item -ItemType Directory -Force -Path $root | Out-Null
  $path=Join-Path $root 'goal-macro.lock'
  $deadline=[DateTime]::UtcNow.AddMilliseconds([Math]::Max(0,$TimeoutMs))
  do {
    try {
      $fs=[IO.File]::Open($path,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
      return [pscustomobject]@{Stream=$fs;Path=$path}
    } catch {
      Start-Sleep -Milliseconds 25
    }
  } while([DateTime]::UtcNow -lt $deadline)
  throw 'GOAL macro is already running. Duplicate press blocked.'
}

function Exit-SagiGoalLock {
  param($Lock)
  if ($null -eq $Lock) { return }
  try { $Lock.Stream.Dispose() } catch {}
  try { Remove-Item -LiteralPath $Lock.Path -Force -ErrorAction SilentlyContinue } catch {}
}

function Write-SagiGoalAudit {
  param($Record)
  try {
    $root=Join-Path $env:LOCALAPPDATA 'SAGI\MatchEnginePOC'
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $path=Join-Path $root 'goal-events.jsonl'
    Add-Content -LiteralPath $path -Value ($Record | ConvertTo-Json -Depth 100 -Compress) -Encoding UTF8
  } catch {}
}

function Invoke-SagiGoalMacro {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [string]$PlayerId='',
    [string]$PlayerName='',
    [string]$PlayerNumber='',
    [string]$PlayerPosition='',
    [string]$PlayerPhoto='',
    [switch]$DryRun
  )

  $macroId='goal_'+[Guid]::NewGuid().ToString('N')
  $started=[DateTime]::UtcNow
  $steps=New-Object System.Collections.Generic.List[object]
  $lock=$null
  $factCommitted=$false
  $degraded=$false

  if ($DryRun) {
    return [pscustomobject][ordered]@{
      ok=$true; macroId=$macroId; side=$Side; dryRun=$true; factCommitted=$false; degraded=$false;
      plan=@(
        'resolve bridge',
        'read existing matchday state',
        'score +1 and persist',
        'ensure graphics overlay',
        'publish GOAL player card',
        'play last replay event',
        'return to main camera',
        'clear GOAL card'
      )
    }
  }

  try {
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $bridge=Resolve-SagiBridge -Config $GoalConfig
    $before=Get-SagiMatchday -BridgeBaseUrl $bridge
    if ($null -eq $before) {
      throw 'No existing matchday state. Open/load the current match in SAGI BROADCAST before running GOAL macro.'
    }

    $fact=Set-SagiGoalFact -State $before -Side $Side
    $null=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $fact
    $factCommitted=$true
    $steps.Add([pscustomobject]@{step='FACT_COMMIT';ok=$true;route='matchday';homeScore=$fact.homeScore;awayScore=$fact.awayScore})

    try {
      $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.graphicsOn)
      $steps.Add([pscustomobject]@{step='GRAPHICS_ON';ok=$r.ok;route=$r.route;error=$r.error})
      if (-not $r.ok) { $degraded=$true }
    } catch {
      $degraded=$true
      $steps.Add([pscustomobject]@{step='GRAPHICS_ON';ok=$false;route='failed';error=$_.Exception.Message})
    }

    $scoreDelay=[int]$GoalConfig.timings.scoreToGoalCardMs
    if ($scoreDelay -gt 0) { Start-Sleep -Milliseconds $scoreDelay }

    $ev=New-SagiGoalEvent -Side $Side -State $fact -PlayerId $PlayerId -PlayerName $PlayerName -PlayerNumber $PlayerNumber -PlayerPosition $PlayerPosition -PlayerPhoto $PlayerPhoto
    $eventState=Add-SagiGoalEventLog -State $fact -Event $ev -BeforeState $before
    Set-SagiProperty -Object $eventState -Name 'event' -Value $ev
    $null=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $eventState
    $steps.Add([pscustomobject]@{step='GOAL_CARD';ok=$true;route='matchday';player=$ev.player.name})

    $goalToReplay=[int]$GoalConfig.timings.goalToReplayMs
    $remaining=[Math]::Max(0,$goalToReplay-$scoreDelay)
    if ($remaining -gt 0) { Start-Sleep -Milliseconds $remaining }

    try {
      $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.replay)
      $steps.Add([pscustomobject]@{step='REPLAY';ok=$r.ok;route=$r.route;error=$r.error})
      if (-not $r.ok) { $degraded=$true }
    } catch {
      $degraded=$true
      $steps.Add([pscustomobject]@{step='REPLAY';ok=$false;route='failed';error=$_.Exception.Message})
    }

    $replayHold=[int]$GoalConfig.timings.replayHoldMs
    if ($replayHold -gt 0) { Start-Sleep -Milliseconds $replayHold }

    try {
      $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.return)
      $steps.Add([pscustomobject]@{step='RETURN';ok=$r.ok;route=$r.route;error=$r.error})
      if (-not $r.ok) { $degraded=$true }
    } catch {
      $degraded=$true
      $steps.Add([pscustomobject]@{step='RETURN';ok=$false;route='failed';error=$_.Exception.Message})
    }

    $eventHold=[int]$GoalConfig.timings.eventHoldMs
    $elapsedAfterCard=$remaining+$replayHold
    $clearWait=[Math]::Max(0,$eventHold-$elapsedAfterCard)
    if ($clearWait -gt 0) { Start-Sleep -Milliseconds $clearWait }

    $clearState=Copy-SagiJsonObject $eventState
    Set-SagiProperty -Object $clearState -Name 'event' -Value ([pscustomobject]@{type='CLEAR_EVENT'})
    $null=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $clearState
    $steps.Add([pscustomobject]@{step='CLEAR_EVENT';ok=$true;route='matchday'})

    $result=[pscustomobject][ordered]@{
      ok=$true
      macroId=$macroId
      side=$Side
      dryRun=$false
      factCommitted=$factCommitted
      degraded=$degraded
      score=([string]$fact.homeScore+':'+[string]$fact.awayScore)
      player=$ev.player
      durationMs=[int]([DateTime]::UtcNow-$started).TotalMilliseconds
      steps=@($steps)
    }
    Write-SagiGoalAudit $result
    return $result
  } catch {
    $result=[pscustomobject][ordered]@{
      ok=$false
      macroId=$macroId
      side=$Side
      dryRun=$false
      factCommitted=$factCommitted
      degraded=$true
      durationMs=[int]([DateTime]::UtcNow-$started).TotalMilliseconds
      steps=@($steps)
      error=$_.Exception.Message
    }
    Write-SagiGoalAudit $result
    return $result
  } finally {
    Exit-SagiGoalLock $lock
  }
}

Export-ModuleMember -Function Get-SagiGoalConfig,Resolve-SagiBridge,Get-SagiMatchday,Set-SagiGoalFact,New-SagiGoalEvent,Invoke-SagiGoalMacro
