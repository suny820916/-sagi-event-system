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
  $supported=@('SAGI_GOAL_MACRO_V1','SAGI_GOAL_REPLAY_V13')
  if (-not ($supported -contains [string]$cfg.schema)) {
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


function Invoke-SagiApexVmixCommand {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)][string]$FunctionName,
    [string]$Value='',
    [string]$Channel='',
    [string]$Label=''
  )

  $cmd=[pscustomobject][ordered]@{
    commandId=([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,5))
    functionName=$FunctionName
    input=''
    duration=0
    value=$Value
    channel=$Channel
    label=$Label
    issuedAt=[DateTime]::UtcNow.ToString('o')
    version='V4.31.0-LAN'
  }

  $r=Invoke-SagiJsonHttp -Uri ($BridgeBaseUrl.TrimEnd('/')+'/api/vmix') -Method POST -Body $cmd -TimeoutMs 5000
  $ack=$null
  try { $ack=$r.Content | ConvertFrom-Json } catch {}
  if($null -eq $ack -or -not $ack.PSObject.Properties['ok'] -or $ack.ok -ne $true){
    throw ('APEX vMix command not confirmed: '+$FunctionName)
  }

  return [pscustomobject]@{
    ok=$true
    functionName=$FunctionName
    value=$Value
    channel=$Channel
    commandId=[string]$cmd.commandId
  }
}


function Invoke-SagiVmixReplayDirect {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][string]$FunctionName,
    [string]$Value='',
    [string]$Channel='',
    [string]$Label=''
  )
  $allowed=@(
    'ReplayStartRecording','ReplayLive','ReplayMarkInOutLive',
    'ReplaySetLastEventText','ReplayCopyLastEvent',
    'ReplaySelectChannelA','ReplaySelectEvents1','ReplaySelectEvents2','ReplaySelectEvents3','ReplaySelectEvents4',
    'ReplaySelectEvents5','ReplaySelectEvents6','ReplaySelectEvents7','ReplaySelectEvents8',
    'ReplayPlayAllEventsToOutput','ReplayPlayEventToOutput','ReplayPlayLastEventToOutput',
    'ReplayStopEvents'
  )
  if(-not ($allowed -contains $FunctionName)){throw ('Blocked SAGI replay function: '+$FunctionName)}
  $base=[string]$CompanionConfig.vmixApiUrl
  if([string]::IsNullOrWhiteSpace($base)){throw 'vMix API URL is missing from Companion config.'}
  $pairs=[System.Collections.Generic.List[string]]::new()
  $pairs.Add('Function='+[uri]::EscapeDataString($FunctionName))
  if(-not [string]::IsNullOrWhiteSpace($Value)){$pairs.Add('Value='+[uri]::EscapeDataString($Value))}
  if(-not [string]::IsNullOrWhiteSpace($Channel)){$pairs.Add('Channel='+[uri]::EscapeDataString($Channel))}
  $uri=$base+($(if($base.Contains('?')){'&'}else{'?'}))+($pairs -join '&')
  $timeout=1500
  try{$timeout=[int]$CompanionConfig.timeoutMs}catch{}
  if($timeout -le 0){$timeout=1500}
  $sec=[Math]::Max(1,[Math]::Ceiling($timeout/1000.0))
  $null=Invoke-WebRequest -UseBasicParsing -Uri $uri -Method GET -TimeoutSec $sec
  return [pscustomobject]@{ok=$true;functionName=$FunctionName;value=$Value;channel=$Channel;label=$Label}
}

function Get-SagiReplayWorkflowConfig {
  param($GoalConfig)
  $replaySeconds=8
  $refereeSeconds=12
  $highlightListIndex=6
  $refereeListIndex=7
  try{$replaySeconds=[int]$GoalConfig.timings.replaySeconds}catch{}
  try{$refereeSeconds=[int]$GoalConfig.replayWorkflow.refereeSeconds}catch{}
  try{$highlightListIndex=[int]$GoalConfig.replayWorkflow.highlightListIndex}catch{}
  try{$refereeListIndex=[int]$GoalConfig.replayWorkflow.refereeListIndex}catch{}
  if(-not (@(5,8,12) -contains $replaySeconds)){$replaySeconds=8}
  if(-not (@(5,8,12,15,20) -contains $refereeSeconds)){$refereeSeconds=12}
  # Compatibility baseline: vMix Replay Event Lists 1-8.
  if($highlightListIndex -lt 0 -or $highlightListIndex -gt 7){$highlightListIndex=6}
  if($refereeListIndex -lt 0 -or $refereeListIndex -gt 7){$refereeListIndex=7}
  if($highlightListIndex -eq $refereeListIndex){$highlightListIndex=6;$refereeListIndex=7}
  return [pscustomobject]@{
    replaySeconds=$replaySeconds
    refereeSeconds=$refereeSeconds
    highlightListIndex=$highlightListIndex
    refereeListIndex=$refereeListIndex
    highlightSelectFunction=('ReplaySelectEvents'+[string]($highlightListIndex+1))
    refereeSelectFunction=('ReplaySelectEvents'+[string]($refereeListIndex+1))
  }
}

function Test-SagiReplayMarkerFlag {
  param($Marker,[Parameter(Mandatory=$true)][string]$Name)
  try{
    $p=$Marker.PSObject.Properties[$Name]
    if($null -eq $p){return $false}
    return [bool]$p.Value
  }catch{return $false}
}

function New-SagiReplayWorkflowMarker {
  param(
    [Parameter(Mandatory=$true)]$State,
    [Parameter(Mandatory=$true)][string]$Kind,
    [Parameter(Mandatory=$true)][string]$Label,
    [int]$ClipSeconds=8,
    [bool]$Highlight=$false,
    [bool]$Referee=$false,
    [string]$Bank='MAIN'
  )
  $sec=[int][Math]::Floor((Get-SagiClockSeconds -State $State))
  return [pscustomobject][ordered]@{
    id=('rpl_'+[Guid]::NewGuid().ToString('N'))
    type='REPLAY'
    replayKind=$Kind
    label=$Label
    at=Get-SagiClockText -State $State
    seconds=$sec
    score=([string]$State.homeScore+'-'+[string]$State.awayScore)
    clipSeconds=$ClipSeconds
    videoBound=$true
    highlight=$Highlight
    referee=$Referee
    bank=$Bank
    createdAt=[DateTime]::UtcNow.ToString('o')
  }
}

function Add-SagiReplayWorkflowMarker {
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)]$Marker
  )
  $fresh=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl
  $next=Copy-SagiJsonObject $fresh
  $list=@()
  try{if($null -ne $next.sagiReplayWorkflowMarkers){$list=@($next.sagiReplayWorkflowMarkers)}}catch{}
  $merged=@($Marker)+@($list)
  if($merged.Count -gt 80){$merged=@($merged|Select-Object -First 80)}
  Set-SagiProperty -Object $next -Name 'sagiReplayWorkflowMarkers' -Value $merged
  $ack=Publish-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl -State $next
  return [pscustomobject]@{marker=$Marker;revision=$ack.revision}
}

function Set-SagiReplayMarkerHighlight {
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)][string]$MarkerId
  )
  $fresh=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl
  $next=Copy-SagiJsonObject $fresh
  $list=@()
  try{$list=@($next.sagiReplayWorkflowMarkers)}catch{}
  $found=$false
  foreach($m in $list){
    if([string]$m.id -eq $MarkerId){
      Set-SagiProperty -Object $m -Name 'highlight' -Value $true
      Set-SagiProperty -Object $m -Name 'bank' -Value 'HIGHLIGHT'
      $found=$true
      break
    }
  }
  if(-not $found){throw ('Replay marker not found: '+$MarkerId)}
  Set-SagiProperty -Object $next -Name 'sagiReplayWorkflowMarkers' -Value $list
  $ack=Publish-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl -State $next
  return $ack
}

function Get-SagiLatestReplayWorkflowMarker {
  param($State)
  try{
    foreach($m in @($State.sagiReplayWorkflowMarkers)){
      $bound=$false
      try{$bound=[bool]$m.videoBound}catch{}
      if($bound){return $m}
    }
  }catch{}
  return $null
}

function Invoke-SagiReplayLatestPlay {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [switch]$DryRun
  )
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.LATEST.PLAY'}}
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectEvents1' -Channel 'A' -Label 'select normal replay list'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectChannelA' -Label 'select replay A'
  $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.replay)
  if(-not $r.ok){throw $r.error}
  return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.LATEST.PLAY';route=$r.route}
}

function Invoke-SagiReplayGenerate {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [int]$Seconds=8,
    [switch]$DryRun
  )
  if(-not (@(5,8,12) -contains $Seconds)){$Seconds=8}
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.GENERATE';seconds=$Seconds}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectEvents1' -Channel 'A' -Label 'select normal replay list'
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayStartRecording' -Label 'UTC manual replay recording'
    Start-Sleep -Milliseconds 120
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayLive' -Label 'UTC manual replay live'
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayMarkInOutLive' -Value ([string]$Seconds) -Label ('UTC manual replay previous '+$Seconds+'s')
    Start-Sleep -Milliseconds 350
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $marker=New-SagiReplayWorkflowMarker -State $fresh -Kind 'MANUAL' -Label '手动回放' -ClipSeconds $Seconds -Highlight $false -Referee $false -Bank 'MAIN'
    try{$null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySetLastEventText' -Value (($marker.at)+' 手动回放') -Label 'label manual replay'}catch{}
    $saved=Add-SagiReplayWorkflowMarker -BridgeBaseUrl $bridge -Marker $marker
    return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.GENERATE';seconds=$Seconds;marker=$marker;revision=$saved.revision}
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiReplayCaptureHighlight {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [int]$Seconds=8,
    [switch]$DryRun
  )
  if(-not (@(5,8,12) -contains $Seconds)){$Seconds=8}
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.HIGHLIGHT.CAPTURE';seconds=$Seconds}}
  $generated=Invoke-SagiReplayGenerate -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Seconds $Seconds
  if(-not $generated.ok){return $generated}
  $highlight=Invoke-SagiReplayAddHighlight -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig
  return [pscustomobject]@{
    ok=$true;dryRun=$false;command='SAGI.REPLAY.HIGHLIGHT.CAPTURE';seconds=$Seconds;
    marker=$generated.marker;highlightMarkerId=$highlight.markerId;listIndex=$highlight.listIndex
  }
}

function Invoke-SagiReplayAbort {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [switch]$DryRun
  )
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.ABORT'}}
  $stopOk=$true;$stopError=''
  try{$null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayStopEvents' -Channel 'A' -Label 'UTC abort Replay A'}catch{$stopOk=$false;$stopError=$_.Exception.Message}
  $ret=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.return)
  if(-not $ret.ok){throw $ret.error}
  return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.ABORT';stopOk=$stopOk;stopError=$stopError;returnRoute=$ret.route}
}

function Invoke-SagiLatestRefereeReplay {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [switch]$DryRun
  )
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $latest=$null
  try{
    foreach($m in @($state.sagiReplayWorkflowMarkers)){
      if((Test-SagiReplayMarkerFlag -Marker $m -Name 'videoBound') -and (Test-SagiReplayMarkerFlag -Marker $m -Name 'referee')){$latest=$m;break}
    }
  }catch{}
  if($null -eq $latest){throw 'No referee replay event is available.'}
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.REFEREE.LATEST';markerId=[string]$latest.id}}
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName $cfg.refereeSelectFunction -Channel 'A' -Label 'select SAGI referee list'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectChannelA' -Label 'select replay A'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayPlayLastEventToOutput' -Channel 'A' -Label 'play latest referee event'
  return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.REFEREE.LATEST';markerId=[string]$latest.id;at=[string]$latest.at}
}

function Invoke-SagiReplayAddHighlight {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [switch]$DryRun
  )
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $marker=Get-SagiLatestReplayWorkflowMarker -State $state
  if($null -eq $marker){throw 'No SAGI replay is available to add to highlights.'}
  try{if([bool]$marker.highlight){return [pscustomobject]@{ok=$true;dryRun=[bool]$DryRun;command='SAGI.REPLAY.HIGHLIGHT.ADD';alreadyHighlighted=$true;markerId=[string]$marker.id}}}catch{}
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.HIGHLIGHT.ADD';markerId=[string]$marker.id;listIndex=$cfg.highlightListIndex}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayCopyLastEvent' -Value ([string]$cfg.highlightListIndex) -Label 'copy last replay to SAGI highlights'
    $ack=Set-SagiReplayMarkerHighlight -BridgeBaseUrl $bridge -MarkerId ([string]$marker.id)
    return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.HIGHLIGHT.ADD';markerId=[string]$marker.id;listIndex=$cfg.highlightListIndex;revision=$ack.revision}
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiRefereeReplayMark {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [switch]$DryRun
  )
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.REFEREE.MARK';seconds=$cfg.refereeSeconds;listIndex=$cfg.refereeListIndex}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectEvents1' -Channel 'A' -Label 'select normal replay list'
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayStartRecording' -Label 'referee replay recording'
    Start-Sleep -Milliseconds 120
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayLive' -Label 'referee replay live'
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayMarkInOutLive' -Value ([string]$cfg.refereeSeconds) -Label ('referee event previous '+$cfg.refereeSeconds+'s')
    Start-Sleep -Milliseconds 350
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $marker=New-SagiReplayWorkflowMarker -State $fresh -Kind 'REFEREE' -Label '裁判事件' -ClipSeconds $cfg.refereeSeconds -Highlight $false -Referee $true -Bank 'REFEREE'
    try{$null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySetLastEventText' -Value (($marker.at)+' 裁判事件') -Label 'label referee replay'}catch{}
    $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayCopyLastEvent' -Value ([string]$cfg.refereeListIndex) -Label 'copy referee event to SAGI referee bank'
    $saved=Add-SagiReplayWorkflowMarker -BridgeBaseUrl $bridge -Marker $marker
    return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.REFEREE.MARK';seconds=$cfg.refereeSeconds;marker=$marker;listIndex=$cfg.refereeListIndex;revision=$saved.revision}
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiRefereeReplayPlay {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][string]$MarkerId,
    [switch]$DryRun
  )
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $refs=@()
  try{$refs=@($state.sagiReplayWorkflowMarkers|Where-Object{(Test-SagiReplayMarkerFlag -Marker $_ -Name 'videoBound') -and (Test-SagiReplayMarkerFlag -Marker $_ -Name 'referee')})}catch{}
  $index=-1
  for($i=0;$i -lt $refs.Count;$i++){if([string]$refs[$i].id -eq $MarkerId){$index=$i;break}}
  if($index -lt 0){throw 'Referee replay marker not found.'}
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.REPLAY.REFEREE.PLAY';markerId=$MarkerId;eventIndex=$index}}
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName $cfg.refereeSelectFunction -Channel 'A' -Label 'select SAGI referee list'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectChannelA' -Label 'select replay A'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayPlayEventToOutput' -Value ([string]$index) -Channel 'A' -Label ('play referee marker '+$MarkerId)
  return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.REPLAY.REFEREE.PLAY';markerId=$MarkerId;eventIndex=$index}
}

function Invoke-SagiHighlightsPlay {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HALF','FULL')][string]$Mode,
    [switch]$DryRun
  )
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $count=0
  try{$count=@($state.sagiReplayWorkflowMarkers|Where-Object{(Test-SagiReplayMarkerFlag -Marker $_ -Name 'videoBound') -and (Test-SagiReplayMarkerFlag -Marker $_ -Name 'highlight')}).Count}catch{}
  if($count -le 0){throw 'No highlight replay events are available.'}
  $cmd=if($Mode -eq 'HALF'){'SAGI.REPLAY.HIGHLIGHTS.HALF'}else{'SAGI.REPLAY.HIGHLIGHTS.FULL'}
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command=$cmd;count=$count;listIndex=$cfg.highlightListIndex}}
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName $cfg.highlightSelectFunction -Channel 'A' -Label 'select SAGI highlights list'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectChannelA' -Label 'select replay A'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayPlayAllEventsToOutput' -Channel 'A' -Label (($Mode.ToLowerInvariant())+' highlights')
  return [pscustomobject]@{ok=$true;dryRun=$false;command=$cmd;count=$count;listIndex=$cfg.highlightListIndex}
}

function Add-SagiGoalReplayToHighlightsBestEffort {
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side
  )
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $cfg=Get-SagiReplayWorkflowConfig -GoalConfig $GoalConfig
  $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
  $team=Get-SagiTeamName -State $fresh -Side $Side
  $marker=New-SagiReplayWorkflowMarker -State $fresh -Kind 'GOAL' -Label ('进球 · '+$team) -ClipSeconds $cfg.replaySeconds -Highlight $true -Referee $false -Bank 'HIGHLIGHT'
  $null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplayCopyLastEvent' -Value ([string]$cfg.highlightListIndex) -Label 'auto copy goal replay to SAGI highlights'
  $saved=Add-SagiReplayWorkflowMarker -BridgeBaseUrl $bridge -Marker $marker
  return [pscustomobject]@{ok=$true;marker=$marker;revision=$saved.revision;listIndex=$cfg.highlightListIndex}
}


$script:SagiBridgeCacheBase=''
$script:SagiBridgeCacheKey=''
$script:SagiBridgeCacheAt=[DateTime]::MinValue

function Resolve-SagiBridge {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$Config)

  $candidates=@($Config.bridgeCandidates | ForEach-Object { ([string]$_).TrimEnd('/') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
  $cacheKey=($candidates -join '|')
  if(
    -not [string]::IsNullOrWhiteSpace($script:SagiBridgeCacheBase) -and
    $script:SagiBridgeCacheKey -eq $cacheKey -and
    (([DateTime]::UtcNow-$script:SagiBridgeCacheAt).TotalSeconds -lt 8)
  ){
    return $script:SagiBridgeCacheBase
  }

  foreach ($base in $candidates) {
    try {
      $r=Invoke-SagiJsonHttpRetry -Uri ($base+'/api/matchday?goalProbe='+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) -Method GET -TimeoutMs 1500 -Attempts 2
      $h=$r.Content | ConvertFrom-Json
      $looksLikeApex=$false
      try { if($h.ok -eq $true){$looksLikeApex=$true} } catch {}
      try { if($h.PSObject.Properties['commandId'] -or $h.PSObject.Properties['fixtureKey'] -or $h.PSObject.Properties['homeScore']){$looksLikeApex=$true} } catch {}
      if ($looksLikeApex) {
        $script:SagiBridgeCacheBase=$base
        $script:SagiBridgeCacheKey=$cacheKey
        $script:SagiBridgeCacheAt=[DateTime]::UtcNow
        return $base
      }
    } catch {}
  }
  throw 'SAGI APEX not found at configured bridgeCandidates (current RC2 should be http://127.0.0.1:28190). Start SAGI RC2/APEX first.'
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
    [Parameter(Mandatory=$true)]$State,
    $KnownRemote=$null
  )

  # APEX LIVE contract:
  # - Bridge is SSOT.
  # - Every NEW match event uses current remote revision + 1.
  # - Every event gets a new commandId.
  # - HTTP 409 is a conflict: do not force or blind-retry; re-read Bridge and abort.
  $remote=$KnownRemote
  if($null -eq $remote){$remote=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl}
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

function Get-SagiClockSeconds {
  param($State)
  $sec=0.0
  try{
    if($State.PSObject.Properties['clockBase']){
      $sec=[double]$State.clockBase
      $running=[bool]$State.clockRunning
      $startedRaw=$State.clockStartedAt
      if($running -and $startedRaw){
        $n=0.0
        if([double]::TryParse([string]$startedRaw,[ref]$n) -and $n -gt 100000000000){
          $now=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
          $sec += [Math]::Max(0,($now-$n)/1000.0)
        }else{
          try{
            $started=[DateTimeOffset]::Parse([string]$startedRaw)
            $sec += [Math]::Max(0,([DateTimeOffset]::UtcNow-$started).TotalSeconds)
          }catch{}
        }
      }
      return [Math]::Max(0,$sec)
    }
  }catch{}
  try{
    $clock=$State.clock
    $sec=[double]$clock.baseSeconds
    if($clock.running -and $clock.startedAt){
      $started=[DateTimeOffset]::Parse([string]$clock.startedAt)
      $sec += ([DateTimeOffset]::UtcNow-$started).TotalSeconds
    }
  }catch{}
  return [Math]::Max(0,$sec)
}

function Get-SagiClockText {
  param($State)
  try {
    $sec=Get-SagiClockSeconds -State $State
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
    [string]$PlayerPhoto='',
    [switch]$DisplayOnly
  )

  $team = if ($Side -eq 'HOME') {
    if ($State.home) {[string]$State.home} elseif ($State.homeShort) {[string]$State.homeShort} else {'HOME'}
  } else {
    if ($State.away) {[string]$State.away} elseif ($State.awayShort) {[string]$State.awayShort} else {'AWAY'}
  }

  if ([string]::IsNullOrWhiteSpace($PlayerName)) { $PlayerName=$team }

  $fixtureKey=''
  try { $fixtureKey=[string]$State.fixtureKey } catch {}

  return [pscustomobject][ordered]@{
    type='GOAL'
    side=$Side
    team=$team
    at=Get-SagiClockText -State $State
    eventId=('goal|'+$fixtureKey+'|'+$Side+'|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
    fixtureKey=$fixtureKey
    sequence=$null
    displayOnly=[bool]$DisplayOnly
    player=[pscustomobject][ordered]@{
      id=$PlayerId
      name=$PlayerName
      number=$PlayerNumber
      position=$PlayerPosition
      photo=$PlayerPhoto
      goals=0
    }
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
    [switch]$DryRun
  )

  $macroId='goalreplay_'+[Guid]::NewGuid().ToString('N')
  $started=[DateTime]::UtcNow
  $steps=[System.Collections.Generic.List[object]]::new()
  $lock=$null
  $factCommitted=$false
  $degraded=$false

  $replaySeconds=8
  try{$replaySeconds=[int]$GoalConfig.timings.replaySeconds}catch{}
  if(-not (@(5,8,12) -contains $replaySeconds)){$replaySeconds=8}

  $markSettleMs=450
  try{$markSettleMs=[int]$GoalConfig.timings.markSettleMs}catch{}
  if($markSettleMs -lt 0){$markSettleMs=450}

  $goalAnimationMs=4400
  try{$goalAnimationMs=[int]$GoalConfig.timings.goalAnimationMs}catch{}
  if($goalAnimationMs -lt 0){$goalAnimationMs=4400}

  $replayHoldMs=$replaySeconds*1000
  try{$replayHoldMs=[int]$GoalConfig.timings.replayHoldMs}catch{}
  if($replayHoldMs -le 0){$replayHoldMs=$replaySeconds*1000}

  if ($DryRun) {
    return [pscustomobject][ordered]@{
      ok=$true; macroId=$macroId; side=$Side; dryRun=$true; factCommitted=$false; degraded=$false;
      command=if($Side -eq 'HOME'){'SAGI.GOAL.REPLAY.HOME'}else{'SAGI.GOAL.REPLAY.AWAY'};
      plan=@(
        ('ReplayStartRecording -> ReplayLive -> ReplayMarkInOutLive('+[string]$replaySeconds+'s)'),
        'wait for replay event settle',
        'commit SCORE +1 and normal GOAL event in one APEX revision',
        ('allow SAGI GOAL animation '+[string]$goalAnimationMs+'ms'),
        'clear GOAL event without rolling score back',
        'ReplaySelectChannelA',
        'play just-generated replay through Companion',
        ('hold replay '+[string]$replayHoldMs+'ms'),
        'ReplayStopEvents channel A',
        'return to main through Companion'
      )
    }
  }

  try {
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $bridge=Resolve-SagiBridge -Config $GoalConfig
    $before=Get-SagiMatchday -BridgeBaseUrl $bridge
    if ($null -eq $before) {
      throw 'No existing matchday state. Open/load the current match in SAGI BROADCAST before running GOAL replay.'
    }

    # V13 PHYSICAL BASELINE: generate the replay event BEFORE changing the score.
    $null=Invoke-SagiApexVmixCommand -BridgeBaseUrl $bridge -FunctionName 'ReplayStartRecording' -Label 'MATCH ENGINE V13 · ensure Instant Replay recording'
    $steps.Add([pscustomobject]@{step='REPLAY_RECORDING';ok=$true;route='apex-vmix';function='ReplayStartRecording'})

    Start-Sleep -Milliseconds 180
    $null=Invoke-SagiApexVmixCommand -BridgeBaseUrl $bridge -FunctionName 'ReplayLive' -Label 'MATCH ENGINE V13 · Replay LIVE before mark'
    $steps.Add([pscustomobject]@{step='REPLAY_LIVE';ok=$true;route='apex-vmix';function='ReplayLive'})

    $null=Invoke-SagiApexVmixCommand -BridgeBaseUrl $bridge -FunctionName 'ReplayMarkInOutLive' -Value ([string]$replaySeconds) -Label ('MATCH ENGINE V13 · generate previous '+$replaySeconds+' seconds')
    $steps.Add([pscustomobject]@{step='REPLAY_GENERATE';ok=$true;route='apex-vmix';function='ReplayMarkInOutLive';seconds=$replaySeconds})

    if($markSettleMs -gt 0){Start-Sleep -Milliseconds $markSettleMs}

    # Only after replay generation is confirmed do we commit the football fact.
    $fact=Copy-SagiJsonObject $before
    $homeScore=0;$awayScore=0
    try{$homeScore=[int]$fact.homeScore}catch{}
    try{$awayScore=[int]$fact.awayScore}catch{}
    if($Side -eq 'HOME'){$homeScore++}else{$awayScore++}
    Set-SagiProperty -Object $fact -Name 'homeScore' -Value $homeScore
    Set-SagiProperty -Object $fact -Name 'awayScore' -Value $awayScore
    Set-SagiProperty -Object $fact -Name 'scoreboardVisible' -Value $true

    $ev=New-SagiGoalEvent -Side $Side -State $before
    $eventState=Add-SagiGoalEventLog -State $fact -Event $ev -BeforeState $before
    Set-SagiProperty -Object $eventState -Name 'event' -Value $ev

    $commit=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $eventState
    $factCommitted=$true
    $steps.Add([pscustomobject]@{step='FACT_AND_GOAL_EVENT';ok=$true;route='matchday';revision=$commit.revision;homeScore=$homeScore;awayScore=$awayScore;displayOnly=$false})

    if($goalAnimationMs -gt 0){Start-Sleep -Milliseconds $goalAnimationMs}

    # GOAL cleanup is best-effort and must never undo a real committed goal.
    try{
      $clearBase=Get-SagiMatchday -BridgeBaseUrl $bridge
      $clear=Copy-SagiJsonObject $clearBase
      Set-SagiProperty -Object $clear -Name 'event' -Value $null
      $clearAck=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $clear
      $steps.Add([pscustomobject]@{step='GOAL_EVENT_CLEAR';ok=$true;route='matchday';revision=$clearAck.revision})
    }catch{
      $degraded=$true
      $steps.Add([pscustomobject]@{step='GOAL_EVENT_CLEAR';ok=$false;route='matchday';error=$_.Exception.Message})
    }

    # Current RC2 contract explicitly selects Replay A before playing the newest event.
    try{
      $null=Invoke-SagiApexVmixCommand -BridgeBaseUrl $bridge -FunctionName 'ReplaySelectChannelA' -Label 'MATCH ENGINE V13 · select Replay A'
      $steps.Add([pscustomobject]@{step='REPLAY_SELECT_A';ok=$true;route='apex-vmix'})
    }catch{
      $degraded=$true
      $steps.Add([pscustomobject]@{step='REPLAY_SELECT_A';ok=$false;route='apex-vmix';error=$_.Exception.Message})
    }

    try {
      $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.replay)
      $steps.Add([pscustomobject]@{step='REPLAY_PLAY';ok=$r.ok;route=$r.route;error=$r.error})
      if (-not $r.ok) { $degraded=$true }
    } catch {
      $degraded=$true
      $steps.Add([pscustomobject]@{step='REPLAY_PLAY';ok=$false;route='failed';error=$_.Exception.Message})
    }

    if($replayHoldMs -gt 0){Start-Sleep -Milliseconds $replayHoldMs}

    try{
      $null=Invoke-SagiApexVmixCommand -BridgeBaseUrl $bridge -FunctionName 'ReplayStopEvents' -Channel 'A' -Label 'MATCH ENGINE V13 · stop Replay A'
      $steps.Add([pscustomobject]@{step='REPLAY_STOP';ok=$true;route='apex-vmix';channel='A'})
    }catch{
      $degraded=$true
      $steps.Add([pscustomobject]@{step='REPLAY_STOP';ok=$false;route='apex-vmix';error=$_.Exception.Message})
    }

    try {
      $r=Invoke-SagiCommand -Config $CompanionConfig -Command ([string]$GoalConfig.commands.return)
      $steps.Add([pscustomobject]@{step='RETURN_MAIN';ok=$r.ok;route=$r.route;error=$r.error})
      if (-not $r.ok) { $degraded=$true }
    } catch {
      $degraded=$true
      $steps.Add([pscustomobject]@{step='RETURN_MAIN';ok=$false;route='failed';error=$_.Exception.Message})
    }

    $truth=Get-SagiMatchday -BridgeBaseUrl $bridge
    $result=[pscustomobject][ordered]@{
      ok=$true
      macroId=$macroId
      command=if($Side -eq 'HOME'){'SAGI.GOAL.REPLAY.HOME'}else{'SAGI.GOAL.REPLAY.AWAY'}
      side=$Side
      dryRun=$false
      factCommitted=$factCommitted
      degraded=$degraded
      replaySeconds=$replaySeconds
      score=([string]$truth.homeScore+':'+[string]$truth.awayScore)
      durationMs=[int]([DateTime]::UtcNow-$started).TotalMilliseconds
      steps=$steps.ToArray()
    }
    Write-SagiGoalAudit $result
    return $result
  } catch {
    $result=[pscustomobject][ordered]@{
      ok=$false
      macroId=$macroId
      command=if($Side -eq 'HOME'){'SAGI.GOAL.REPLAY.HOME'}else{'SAGI.GOAL.REPLAY.AWAY'}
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

function Get-SagiActiveMatchProject {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)][string]$BridgeBaseUrl)

  $r=Invoke-SagiJsonHttpRetry -Uri ($BridgeBaseUrl.TrimEnd('/')+'/api/projects') -Method GET -TimeoutMs 5000 -Attempts 3
  $payload=$r.Content|ConvertFrom-Json
  $projects=@($payload.projects)
  if(-not $projects.Count){throw 'No match projects found in APEX.'}

  $activeId=''
  try{$activeId=[string]$payload.activeProjectId}catch{}
  $project=$null
  if(-not [string]::IsNullOrWhiteSpace($activeId)){
    $project=@($projects|Where-Object{[string]$_.id -eq $activeId}|Select-Object -First 1)
    if($project.Count){$project=$project[0]}else{$project=$null}
  }

  if($null -eq $project){
    $state=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl
    $homeName='';$awayName=''
    try{$homeName=[string]$state.home}catch{}
    try{$awayName=[string]$state.away}catch{}
    foreach($p in $projects){
      try{
        $core=if($p.core -is [string]){([string]$p.core|ConvertFrom-Json)}else{$p.core}
        $ph=[string]$core.package.home
        $pa=[string]$core.package.away
        if($ph -eq $homeName -and $pa -eq $awayName){$project=$p;break}
      }catch{}
    }
  }

  if($null -eq $project){
    throw 'No active match project could be matched to current fixture.'
  }
  return $project
}

function Get-SagiProjectRoster {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side
  )

  $project=Get-SagiActiveMatchProject -BridgeBaseUrl $BridgeBaseUrl
  $core=if($project.core -is [string]){([string]$project.core|ConvertFrom-Json)}else{$project.core}
  if($null -eq $core -or $null -eq $core.teams){throw 'Active match project has no teams roster.'}

  $teamNode=if($Side -eq 'HOME'){$core.teams.HOME}else{$core.teams.AWAY}
  $raw=@($teamNode.roster)
  $photos=$null
  try{$photos=if($Side -eq 'HOME'){$project.assets.photos.HOME}else{$project.assets.photos.AWAY}}catch{}

  $list=[System.Collections.Generic.List[object]]::new()
  foreach($p in $raw){
    $photo=''
    try{
      if($photos){
        $pp=$photos.PSObject.Properties[[string]$p.id]
        if($null -ne $pp){$photo=[string]$pp.Value}
      }
    }catch{}
    if([string]::IsNullOrWhiteSpace($photo)){try{$photo=[string]$p.photo}catch{}}

    $position=''
    try{$position=[string]$p.position}catch{}
    if([string]::IsNullOrWhiteSpace($position)){try{$position=[string]$p.role}catch{}}

    $list.Add([pscustomobject][ordered]@{
      id=[string]$p.id
      name=[string]$p.name
      number=[string]$p.number
      position=$position
      squadType=[string]$p.squadType
      photo=$photo
    })
  }

  return [pscustomobject][ordered]@{
    projectId=[string]$project.id
    side=$Side
    players=$list.ToArray()
  }
}


function Get-SagiObjectPropertyValue {
  param($Object,[string]$Name,$Default=$null)
  try{
    if($null -ne $Object){
      $p=$Object.PSObject.Properties[$Name]
      if($null -ne $p){return $p.Value}
    }
  }catch{}
  return $Default
}

function ConvertTo-SagiPrematchPlayer {
  param($Player,[string]$Photo='',[switch]$StripPhoto)
  $role=[string](Get-SagiObjectPropertyValue $Player 'role' '')
  $position=[string](Get-SagiObjectPropertyValue $Player 'position' $role)
  $id=[string](Get-SagiObjectPropertyValue $Player 'id' '')
  $number=[string](Get-SagiObjectPropertyValue $Player 'number' '')
  $name=[string](Get-SagiObjectPropertyValue $Player 'name' '')
  if([string]::IsNullOrWhiteSpace($Photo)){$Photo=[string](Get-SagiObjectPropertyValue $Player 'photo' '')}
  if($StripPhoto){$Photo=''}
  return [pscustomobject][ordered]@{
    id=$id
    layoutKey=if(-not [string]::IsNullOrWhiteSpace($id)){$id}else{($number+'|'+$name+'|'+$role)}
    name=$name
    number=$number
    role=$role
    position=$position
    captain=[bool](Get-SagiObjectPropertyValue $Player 'captain' $false)
    statLabel=[string](Get-SagiObjectPropertyValue $Player 'statLabel' '')
    statValue=[string](Get-SagiObjectPropertyValue $Player 'statValue' '')
    squadType=[string](Get-SagiObjectPropertyValue $Player 'squadType' 'STARTER')
    photo=$Photo
    mediaUrl=[string](Get-SagiObjectPropertyValue $Player 'mediaUrl' '')
    mediaAction=[string](Get-SagiObjectPropertyValue $Player 'mediaAction' 'STANDARD')
    directorIn=[double](Get-SagiObjectPropertyValue $Player 'directorIn' 0)
    directorOut=[double](Get-SagiObjectPropertyValue $Player 'directorOut' 0)
    directorSpeed=[double](Get-SagiObjectPropertyValue $Player 'directorSpeed' 1)
    directorFreeze=[bool](Get-SagiObjectPropertyValue $Player 'directorFreeze' $false)
    directorFreezeMs=[int](Get-SagiObjectPropertyValue $Player 'directorFreezeMs' 1000)
    directorCamera=[string](Get-SagiObjectPropertyValue $Player 'directorCamera' 'MEDIUM')
  }
}

function Get-SagiPrematchIntroContext {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$GoalConfig)

  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $project=Get-SagiActiveMatchProject -BridgeBaseUrl $bridge
  $core=if($project.core -is [string]){([string]$project.core|ConvertFrom-Json)}else{$project.core}
  if($null -eq $core -or $null -eq $core.teams){throw 'Active match project has no prematch teams.'}

  $package=Get-SagiObjectPropertyValue $core 'package' $null
  if($null -eq $package){$package=[pscustomobject]@{}}
  $assets=Get-SagiObjectPropertyValue $project 'assets' $null
  if($null -eq $assets){$assets=[pscustomobject]@{}}

  $matchday=$null
  try{$matchday=Get-SagiMatchday -BridgeBaseUrl $bridge}catch{}

  $homeTeam=$core.teams.HOME
  $awayTeam=$core.teams.AWAY
  $homeRaw=@(Get-SagiObjectPropertyValue $homeTeam 'roster' @())
  $awayRaw=@(Get-SagiObjectPropertyValue $awayTeam 'roster' @())
  if(-not $homeRaw.Count -or -not $awayRaw.Count){throw 'Prematch roster is empty.'}

  $photos=Get-SagiObjectPropertyValue $assets 'photos' $null
  $photoFor={
    param($side,$id)
    try{
      if($null -ne $photos){
        $node=$photos.PSObject.Properties[$side]
        if($null -ne $node){
          $hit=$node.Value.PSObject.Properties[[string]$id]
          if($null -ne $hit){return [string]$hit.Value}
        }
      }
    }catch{}
    return ''
  }

  $homePlayers=@($homeRaw|ForEach-Object{ConvertTo-SagiPrematchPlayer -Player $_ -Photo (&$photoFor 'HOME' (Get-SagiObjectPropertyValue $_ 'id' ''))})
  $awayPlayers=@($awayRaw|ForEach-Object{ConvertTo-SagiPrematchPlayer -Player $_ -Photo (&$photoFor 'AWAY' (Get-SagiObjectPropertyValue $_ 'id' '') )})

  $homeName=[string](Get-SagiObjectPropertyValue $package 'home' 'HOME')
  $awayName=[string](Get-SagiObjectPropertyValue $package 'away' 'AWAY')
  if($matchday){
    try{if(-not [string]::IsNullOrWhiteSpace([string]$matchday.home)){$homeName=[string]$matchday.home}}catch{}
    try{if(-not [string]::IsNullOrWhiteSpace([string]$matchday.away)){$awayName=[string]$matchday.away}}catch{}
  }

  $homeColor=[string](Get-SagiObjectPropertyValue $package 'homeColor' '#d8b55b')
  $awayColor=[string](Get-SagiObjectPropertyValue $package 'awayColor' '#4c7dff')
  if($matchday){
    try{if(-not [string]::IsNullOrWhiteSpace([string]$matchday.homeColor)){$homeColor=[string]$matchday.homeColor}}catch{}
    try{if(-not [string]::IsNullOrWhiteSpace([string]$matchday.awayColor)){$awayColor=[string]$matchday.awayColor}}catch{}
  }

  $homeCrest=[string](Get-SagiObjectPropertyValue $assets 'homeCrest' '')
  $awayCrest=[string](Get-SagiObjectPropertyValue $assets 'awayCrest' '')
  $stadium=[string](Get-SagiObjectPropertyValue $assets 'stadium' '')
  $eventLogo=[string](Get-SagiObjectPropertyValue $assets 'eventLogo' (Get-SagiObjectPropertyValue $package 'eventLogo' ''))

  Set-SagiProperty -Object $package -Name 'home' -Value $homeName
  Set-SagiProperty -Object $package -Name 'away' -Value $awayName
  Set-SagiProperty -Object $package -Name 'homeCrest' -Value $homeCrest
  Set-SagiProperty -Object $package -Name 'awayCrest' -Value $awayCrest
  Set-SagiProperty -Object $package -Name 'eventLogo' -Value $eventLogo
  Set-SagiProperty -Object $package -Name 'homeColor' -Value $homeColor
  Set-SagiProperty -Object $package -Name 'awayColor' -Value $awayColor

  $show=@()
  try{
    $rawShow=Get-SagiObjectPropertyValue $project 'show' $null
    if($rawShow){
      $show=if($rawShow -is [string]){@(([string]$rawShow|ConvertFrom-Json))}else{@($rawShow)}
    }
  }catch{$show=@()}
  if(-not $show.Count){
    try{$show=@(Get-SagiObjectPropertyValue $core 'show' @())}catch{$show=@()}
  }
  if(-not $show.Count){
    $show=@(
      [pscustomobject]@{id='sting';group='STING';label='赛事标识';duration=2000;transition='FADE';cue='STING';enabled=$true},
      [pscustomobject]@{id='match';group='MATCH';label='比赛信息';duration=3000;transition='FADE';cue='RISER';enabled=$true},
      [pscustomobject]@{id='countdown';group='COUNTDOWN';label='开场倒计时';duration=5000;transition='ZOOM';cue='HIT';enabled=$true},
      [pscustomobject]@{id='home_team';side='HOME';group='TEAM';label='主队开场';duration=2500;transition='FADE';cue='RISER';enabled=$true},
      [pscustomobject]@{id='home_gk';side='HOME';group='GK';label='主队门将';duration=3000;transition='ZOOM';cue='HIT';enabled=$true},
      [pscustomobject]@{id='home_df';side='HOME';group='DF';label='主队后卫';duration=4000;transition='SLIDE';cue='WHOOSH';enabled=$true},
      [pscustomobject]@{id='home_mf';side='HOME';group='MF';label='主队中场';duration=4000;transition='SLIDE';cue='WHOOSH';enabled=$true},
      [pscustomobject]@{id='home_fw';side='HOME';group='FW';label='主队前锋';duration=4000;transition='FADE';cue='HIT';enabled=$true},
      [pscustomobject]@{id='home_full';side='HOME';group='FULL';label='主队完整首发';duration=6000;transition='ZOOM';cue='CROWD';enabled=$true},
      [pscustomobject]@{id='home_sub';side='HOME';group='SUB';label='主队替补名单';duration=5000;transition='SLIDE';cue='WHOOSH';enabled=$true},
      [pscustomobject]@{id='away_team';side='AWAY';group='TEAM';label='客队开场';duration=2500;transition='FADE';cue='RISER';enabled=$true},
      [pscustomobject]@{id='away_gk';side='AWAY';group='GK';label='客队门将';duration=3000;transition='ZOOM';cue='HIT';enabled=$true},
      [pscustomobject]@{id='away_df';side='AWAY';group='DF';label='客队后卫';duration=4000;transition='SLIDE';cue='WHOOSH';enabled=$true},
      [pscustomobject]@{id='away_mf';side='AWAY';group='MF';label='客队中场';duration=4000;transition='SLIDE';cue='WHOOSH';enabled=$true},
      [pscustomobject]@{id='away_fw';side='AWAY';group='FW';label='客队前锋';duration=4000;transition='FADE';cue='HIT';enabled=$true},
      [pscustomobject]@{id='away_full';side='AWAY';group='FULL';label='客队完整首发';duration=6000;transition='ZOOM';cue='CROWD';enabled=$true},
      [pscustomobject]@{id='away_sub';side='AWAY';group='SUB';label='客队替补名单';duration=5000;transition='SLIDE';cue='WHOOSH';enabled=$true}
    )
  }

  $enabled=[System.Collections.Generic.List[object]]::new()
  foreach($s in $show){
    $on=$true
    try{$on=[bool](Get-SagiObjectPropertyValue $s 'enabled' $true)}catch{}
    if($on){$enabled.Add($s)}
  }
  if(-not $enabled.Count){throw 'Prematch show has no enabled steps.'}

  return [pscustomobject][ordered]@{
    bridge=$bridge
    projectId=[string](Get-SagiObjectPropertyValue $project 'id' '')
    package=$package
    homeName=$homeName
    awayName=$awayName
    homeColor=$homeColor
    awayColor=$awayColor
    homeCrest=$homeCrest
    awayCrest=$awayCrest
    stadium=$stadium
    homeTeam=$homeTeam
    awayTeam=$awayTeam
    homePlayers=$homePlayers
    awayPlayers=$awayPlayers
    show=$enabled.ToArray()
  }
}

function New-SagiPrematchIntroState {
  param(
    [Parameter(Mandatory=$true)]$Context,
    [Parameter(Mandatory=$true)]$Step,
    [Parameter(Mandatory=$true)][int]$StepIndex,
    [Parameter(Mandatory=$true)][int]$StepTotal,
    [Parameter(Mandatory=$true)][string]$SessionId
  )

  $group=([string](Get-SagiObjectPropertyValue $Step 'group' 'TEAM')).ToUpperInvariant()
  $side=([string](Get-SagiObjectPropertyValue $Step 'side' 'HOME')).ToUpperInvariant()
  if(@('HOME','AWAY') -notcontains $side){$side='HOME'}
  $duration=[Math]::Max(500,[int](Get-SagiObjectPropertyValue $Step 'duration' 1000))
  $teamNode=if($side -eq 'AWAY'){$Context.awayTeam}else{$Context.homeTeam}
  $all=if($side -eq 'AWAY'){@($Context.awayPlayers)}else{@($Context.homePlayers)}
  $teamName=if($side -eq 'AWAY'){$Context.awayName}else{$Context.homeName}
  $formation=[string](Get-SagiObjectPropertyValue $teamNode 'formation' '4-3-3')
  $customPositions=Get-SagiObjectPropertyValue $teamNode 'customPositions' $null
  $formationLayout=[pscustomobject]@{}
  try{
    if($customPositions){
      $hit=$customPositions.PSObject.Properties[$formation]
      if($null -ne $hit){$formationLayout=$hit.Value}
    }
  }catch{}

  $starters=@($all|Where-Object{([string]$_.squadType).ToUpperInvariant() -ne 'SUB'})
  $subs=@($all|Where-Object{([string]$_.squadType).ToUpperInvariant() -eq 'SUB'})
  $players=@()
  if($group -eq 'FULL'){
    $players=@($starters|ForEach-Object{ConvertTo-SagiPrematchPlayer -Player $_ -StripPhoto})
  }elseif($group -eq 'SUB'){
    $players=@($subs|ForEach-Object{ConvertTo-SagiPrematchPlayer -Player $_ -StripPhoto})
  }elseif(@('GK','DF','MF','FW') -contains $group){
    $players=@($starters|Where-Object{([string]$_.role).ToUpperInvariant() -eq $group})
  }

  $crest=if($side -eq 'AWAY'){$Context.awayCrest}else{$Context.homeCrest}
  $teamColor=if($side -eq 'AWAY'){$Context.awayColor}else{$Context.homeColor}
  $transition=[string](Get-SagiObjectPropertyValue $Step 'transition' 'FADE')
  if($transition -eq 'FLASH'){$transition='FADE'}
  $cue=[string](Get-SagiObjectPropertyValue $Step 'cue' 'NONE')
  $label=[string](Get-SagiObjectPropertyValue $Step 'label' $group)
  $issuedAtMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()

  $allPlayers=@($starters)
  $subPayload=@($subs|ForEach-Object{
    [pscustomobject][ordered]@{
      name=[string]$_.name;number=[string]$_.number;role=[string]$_.role;position=[string]$_.position;
      statLabel=[string]$_.statLabel;statValue=[string]$_.statValue
    }
  })

  $matchFormat=Get-SagiObjectPropertyValue $Context.package 'matchFormat' $null
  if($null -eq $matchFormat){$matchFormat=[pscustomobject]@{mode='11';playerCount=$starters.Count}}
  $playerCount=[int](Get-SagiObjectPropertyValue $matchFormat 'playerCount' $starters.Count)
  if($playerCount -le 0){$playerCount=$starters.Count}

  return [pscustomobject][ordered]@{
    commandId=($issuedAtMs.ToString()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,4))
    programGate='SAGI4311_PROGRAM'
    onAir=$true
    issuedAtMs=$issuedAtMs
    expiresAtMs=($issuedAtMs+$duration+1800)
    group=$group
    side=$side
    team=$teamName
    formation=$formation
    matchFormat=$matchFormat
    playerCount=$playerCount
    startingLabel=('STARTING '+$playerCount)
    players=$players
    formationLayout=$formationLayout
    allPlayers=$allPlayers
    substitutes=$subPayload
    crest=$crest
    stadium=$Context.stadium
    background='tunnel'
    teamColor=$teamColor
    visualVersion='V4.33 RC-PROGRAM-GATE'
    duration=$duration
    show=[pscustomobject][ordered]@{
      sessionId=$SessionId
      stepIndex=$StepIndex
      sequenceIndex=$StepIndex
      stepTotal=$StepTotal
      label=$label
      side=$side
      transition=$transition
      cue=$cue
      autoNext=$true
      isFirst=($StepIndex -eq 0)
      isLast=($StepIndex -eq ($StepTotal-1))
    }
    package=$Context.package
    startedAt=[DateTime]::UtcNow.ToString('o')
  }
}

function Publish-SagiPrematchIntroState {
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)]$IntroState
  )
  $patch=[pscustomobject]@{lineupIntro=$IntroState}
  $r=Invoke-SagiJsonHttp -Uri ($BridgeBaseUrl.TrimEnd('/')+'/api/state') -Method POST -Body $patch -TimeoutMs 2500
  $ack=$null
  try{$ack=$r.Content|ConvertFrom-Json}catch{}
  if($null -ne $ack -and $ack.PSObject.Properties['ok'] -and -not [bool]$ack.ok){
    throw 'Bridge rejected prematch graphics state.'
  }
  return $true
}

function Invoke-SagiPrematchFullIntro {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [switch]$DryRun
  )
  $ctx=Get-SagiPrematchIntroContext -GoalConfig $GoalConfig
  $steps=@($ctx.show)
  $totalMs=0
  foreach($s in $steps){$totalMs += [Math]::Max(500,[int](Get-SagiObjectPropertyValue $s 'duration' 1000))}
  if($DryRun){
    return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.PREMATCH.FULL_INTRO';projectId=$ctx.projectId;steps=$steps.Count;durationMs=$totalMs}
  }

  $session='utc_'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  for($i=0;$i -lt $steps.Count;$i++){
    $step=$steps[$i]
    $state=New-SagiPrematchIntroState -Context $ctx -Step $step -StepIndex $i -StepTotal $steps.Count -SessionId $session
    $null=Publish-SagiPrematchIntroState -BridgeBaseUrl $ctx.bridge -IntroState $state
    Start-Sleep -Milliseconds ([int]$state.duration)
  }

  $issued=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $clear=[pscustomobject][ordered]@{
    commandId=($issued.ToString()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,4))
    programGate='SAGI4311_PROGRAM'
    onAir=$true
    issuedAtMs=$issued
    expiresAtMs=($issued+500)
    group='CLEAR'
    side='HOME'
    team=$ctx.homeName
    formation='4-3-3'
    matchFormat=(Get-SagiObjectPropertyValue $ctx.package 'matchFormat' ([pscustomobject]@{mode='11';playerCount=11}))
    playerCount=11
    startingLabel=''
    players=@()
    formationLayout=[pscustomobject]@{}
    allPlayers=@()
    substitutes=@()
    crest=''
    stadium=$ctx.stadium
    background='transparent'
    teamColor=$ctx.homeColor
    visualVersion='V4.33 RC-PROGRAM-GATE'
    duration=200
    show=[pscustomobject]@{sessionId=$session;stepIndex=-1;sequenceIndex=-1;stepTotal=1;label='完整出场结束自动清屏';side='HOME';transition='CUT';cue='NONE';autoNext=$false;isFirst=$false;isLast=$true}
    package=$ctx.package
    startedAt=[DateTime]::UtcNow.ToString('o')
  }
  $null=Publish-SagiPrematchIntroState -BridgeBaseUrl $ctx.bridge -IntroState $clear
  return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.PREMATCH.FULL_INTRO';projectId=$ctx.projectId;steps=$steps.Count;durationMs=$totalMs;sessionId=$session}
}


function Invoke-SagiGoalPlayerCard {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)][string]$PlayerId,
    [int]$HoldMs=4600,
    [switch]$DryRun
  )

  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  if($null -eq $state){throw 'No current APEX matchday state.'}

  $rosterInfo=Get-SagiProjectRoster -BridgeBaseUrl $bridge -Side $Side
  $player=@($rosterInfo.players|Where-Object{[string]$_.id -eq $PlayerId}|Select-Object -First 1)
  if(-not $player.Count){throw ('Player not found in active '+$Side+' roster: '+$PlayerId)}
  $player=$player[0]

  if($DryRun){
    return [pscustomobject][ordered]@{
      ok=$true;dryRun=$true;command=('SAGI.GOAL.CARD.'+$Side);side=$Side;
      player=[pscustomobject]@{id=$player.id;name=$player.name;number=$player.number;position=$player.position};
      score=([string]$state.homeScore+':'+[string]$state.awayScore);
      holdMs=$HoldMs
    }
  }

  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)

    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $beforeHome=[int]$fresh.homeScore
    $beforeAway=[int]$fresh.awayScore
    $team=if($Side -eq 'HOME'){
      if($fresh.home){[string]$fresh.home}else{'HOME'}
    }else{
      if($fresh.away){[string]$fresh.away}else{'AWAY'}
    }

    $ev=[pscustomobject][ordered]@{
      type='GOAL'
      displayOnly=$true
      side=$Side
      team=$team
      player=[pscustomobject][ordered]@{
        id=[string]$player.id
        name=[string]$player.name
        number=[string]$player.number
        position=[string]$player.position
        photo=[string]$player.photo
        goals=0
      }
      at=Get-SagiClockText -State $fresh
      eventId=('goalcard|'+[string]$fresh.fixtureKey+'|'+$Side+'|'+[string]$player.id+'|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
      fixtureKey=[string]$fresh.fixtureKey
      sequence=$null
    }

    $eventState=Copy-SagiJsonObject $fresh
    Set-SagiProperty -Object $eventState -Name 'event' -Value $ev
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $eventState

    # Immediate safety verification: this independent card must never change score.
    $afterPublish=Get-SagiMatchday -BridgeBaseUrl $bridge
    if([int]$afterPublish.homeScore -ne $beforeHome -or [int]$afterPublish.awayScore -ne $beforeAway){
      throw 'GOAL player card safety check failed: score changed unexpectedly.'
    }

    if($HoldMs -gt 0){Start-Sleep -Milliseconds $HoldMs}

    $clearOk=$true;$clearError=$null;$clearSkippedNewerEvent=$false
    try{
      $clearBase=Get-SagiMatchday -BridgeBaseUrl $bridge
      $currentEventId=''
      try{$currentEventId=[string]$clearBase.event.eventId}catch{}
      if($currentEventId -eq [string]$ev.eventId){
        $clear=Copy-SagiJsonObject $clearBase
        Set-SagiProperty -Object $clear -Name 'event' -Value $null
        $null=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $clear
      }else{
        # A newer event arrived during the 4.6s card hold. Never clear someone else's event.
        $clearSkippedNewerEvent=$true
      }
    }catch{
      $clearOk=$false;$clearError=$_.Exception.Message
    }

    $truth=Get-SagiMatchday -BridgeBaseUrl $bridge
    return [pscustomobject][ordered]@{
      ok=$true;dryRun=$false;command=('SAGI.GOAL.CARD.'+$Side);side=$Side;
      player=[pscustomobject]@{id=$player.id;name=$player.name;number=$player.number;position=$player.position};
      scoreAtPublish=([string]$beforeHome+':'+[string]$beforeAway);
      scoreNow=([string]$truth.homeScore+':'+[string]$truth.awayScore);
      scoreUnchangedAtPublish=$true;
      revision=$ack.revision;displayOnly=$true;holdMs=$HoldMs;
      clearOk=$clearOk;clearError=$clearError;clearSkippedNewerEvent=$clearSkippedNewerEvent
    }
  }finally{
    Exit-SagiGoalLock $lock
  }
}


function Get-SagiTeamName {
  param($State,[ValidateSet('HOME','AWAY')][string]$Side)
  if($Side -eq 'HOME'){
    try{if($State.home){return [string]$State.home}}catch{}
    try{if($State.homeShort){return [string]$State.homeShort}}catch{}
    return 'HOME'
  }
  try{if($State.away){return [string]$State.away}}catch{}
  try{if($State.awayShort){return [string]$State.awayShort}}catch{}
  return 'AWAY'
}

function Get-SagiRosterPlayer {
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)][string]$PlayerId
  )
  $info=Get-SagiProjectRoster -BridgeBaseUrl $BridgeBaseUrl -Side $Side
  $p=@($info.players|Where-Object{[string]$_.id -eq $PlayerId}|Select-Object -First 1)
  if(-not $p.Count){throw ('Player not found in active '+$Side+' roster: '+$PlayerId)}
  return $p[0]
}

function Add-SagiMatchEventLog {
  param($State,$Event,$BeforeState)
  $next=Copy-SagiJsonObject $State
  $list=@()
  try{if($null -ne $next.eventLog){$list=@($next.eventLog)}}catch{}
  $bh=0;$ba=0;$bhr=0;$bar=0
  try{$bh=[int]$BeforeState.homeScore}catch{}
  try{$ba=[int]$BeforeState.awayScore}catch{}
  try{$bhr=[int]$BeforeState.homeRedCards}catch{}
  try{$bar=[int]$BeforeState.awayRedCards}catch{}
  $item=[pscustomobject][ordered]@{
    id=('ev_'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()+'_'+[Guid]::NewGuid().ToString('N').Substring(0,4))
    createdAt=[DateTime]::UtcNow.ToString('o')
    event=$Event
    beforeHomeScore=$bh
    beforeAwayScore=$ba
    beforeHomeRed=$bhr
    beforeAwayRed=$bar
  }
  $merged=@($item)+@($list)
  if($merged.Count -gt 40){$merged=@($merged|Select-Object -First 40)}
  Set-SagiProperty -Object $next -Name 'eventLog' -Value $merged
  return $next
}

function Clear-SagiOwnedEvent {
  param(
    [Parameter(Mandatory=$true)][string]$BridgeBaseUrl,
    [Parameter(Mandatory=$true)][string]$EventId
  )
  $clearBase=Get-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl
  $current=''
  try{$current=[string]$clearBase.event.eventId}catch{}
  if($current -ne $EventId){
    return [pscustomobject]@{ok=$true;skippedNewerEvent=$true;revision=$null}
  }
  $clear=Copy-SagiJsonObject $clearBase
  Set-SagiProperty -Object $clear -Name 'event' -Value $null
  $ack=Publish-SagiMatchday -BridgeBaseUrl $BridgeBaseUrl -State $clear
  return [pscustomobject]@{ok=$true;skippedNewerEvent=$false;revision=$ack.revision}
}

function Test-SagiPenaltyActive {
  param($State)
  try{if([bool]$State.penaltyShootout.started){return $true}}catch{}
  try{if([bool]$State.simplePenalty.visible){return $true}}catch{}
  try{if(@($State.penaltyShootout.history).Count -gt 0){return $true}}catch{}
  try{if(@($State.simplePenalty.history).Count -gt 0){return $true}}catch{}
  return $false
}


function Get-SagiPenaltyStats {
  param($Penalty)
  $homeAttempts=0;$awayAttempts=0;$homeGoals=0;$awayGoals=0
  foreach($x in @($Penalty.history)){
    $side=([string]$x.side).ToUpperInvariant()
    $result=([string]$x.result).ToUpperInvariant()
    if($side -eq 'HOME'){
      $homeAttempts++
      if($result -eq 'GOAL'){$homeGoals++}
    }elseif($side -eq 'AWAY'){
      $awayAttempts++
      if($result -eq 'GOAL'){$awayGoals++}
    }
  }
  return [pscustomobject]@{
    homeAttempts=$homeAttempts;awayAttempts=$awayAttempts;
    homeGoals=$homeGoals;awayGoals=$awayGoals
  }
}

function Update-SagiPenaltyEvaluation {
  param($Penalty)
  $p=Copy-SagiJsonObject $Penalty
  $rounds=5
  try{$rounds=[int]$p.rounds}catch{}
  if(@(3,5) -notcontains $rounds){$rounds=5}
  Set-SagiProperty -Object $p -Name 'rounds' -Value $rounds
  $st=Get-SagiPenaltyStats -Penalty $p
  $winner=''
  if($st.homeAttempts -le $rounds -and $st.awayAttempts -le $rounds){
    $remH=[Math]::Max(0,$rounds-$st.homeAttempts)
    $remA=[Math]::Max(0,$rounds-$st.awayAttempts)
    if($st.homeGoals -gt ($st.awayGoals+$remA)){$winner='HOME'}
    elseif($st.awayGoals -gt ($st.homeGoals+$remH)){$winner='AWAY'}
  }
  if([string]::IsNullOrWhiteSpace($winner) -and
     $st.homeAttempts -eq $st.awayAttempts -and
     $st.homeAttempts -ge $rounds -and
     $st.homeGoals -ne $st.awayGoals){
    $winner=if($st.homeGoals -gt $st.awayGoals){'HOME'}else{'AWAY'}
  }
  Set-SagiProperty -Object $p -Name 'winner' -Value $winner
  Set-SagiProperty -Object $p -Name 'finished' -Value (-not [string]::IsNullOrWhiteSpace($winner))
  return $p
}

function Get-SagiPenaltyState {
  param($State)
  $started=$false;$rounds=5;$firstSide='HOME';$history=@()
  try{$started=[bool]$State.penaltyShootout.started}catch{}
  try{$rounds=[int]$State.penaltyShootout.rounds}catch{}
  if(@(3,5) -notcontains $rounds){$rounds=5}
  try{$firstSide=([string]$State.penaltyShootout.firstSide).ToUpperInvariant()}catch{}
  if(@('HOME','AWAY') -notcontains $firstSide){$firstSide='HOME'}
  try{$history=@($State.penaltyShootout.history)}catch{}
  $clean=@()
  $expected=$firstSide
  foreach($x in $history){
    $side=([string]$x.side).ToUpperInvariant()
    $result=([string]$x.result).ToUpperInvariant()
    if(@('HOME','AWAY') -notcontains $side){continue}
    if(@('GOAL','MISS') -notcontains $result){continue}
    if($side -ne $expected){break}
    $kickId='';$at=''
    try{$kickId=[string]$x.kickId}catch{}
    try{$at=[string]$x.at}catch{}
    $clean+=,[pscustomobject][ordered]@{
      kickId=$kickId;side=$side;result=$result;at=$at
    }
    $expected=if($expected -eq 'HOME'){'AWAY'}else{'HOME'}
  }
  $p=[pscustomobject][ordered]@{
    started=$started;rounds=$rounds;firstSide=$firstSide;
    history=@($clean);winner='';finished=$false
  }
  return (Update-SagiPenaltyEvaluation -Penalty $p)
}

function Get-SagiPenaltyNextSide {
  param($Penalty)
  $p=Update-SagiPenaltyEvaluation -Penalty $Penalty
  if([bool]$p.finished){return ''}
  $first=if(([string]$p.firstSide).ToUpperInvariant() -eq 'AWAY'){'AWAY'}else{'HOME'}
  return $(if(@($p.history).Count%2 -eq 0){$first}else{if($first -eq 'HOME'){'AWAY'}else{'HOME'}})
}

function Get-SagiPenaltyCurrentRound {
  param($Penalty)
  $st=Get-SagiPenaltyStats -Penalty $Penalty
  return ([Math]::Min($st.homeAttempts,$st.awayAttempts)+1)
}

function Test-SagiPenaltySuddenDeath {
  param($Penalty)
  $p=Update-SagiPenaltyEvaluation -Penalty $Penalty
  $st=Get-SagiPenaltyStats -Penalty $p
  $rounds=[int]$p.rounds
  return ([Math]::Min($st.homeAttempts,$st.awayAttempts) -ge $rounds -or [Math]::Max($st.homeAttempts,$st.awayAttempts) -gt $rounds)
}

function Set-SagiPenaltyOnState {
  param(
    [Parameter(Mandatory=$true)]$State,
    [Parameter(Mandatory=$true)]$Penalty,
    [bool]$Visible=$true
  )
  $next=Copy-SagiJsonObject $State
  $p=Update-SagiPenaltyEvaluation -Penalty $Penalty
  $st=Get-SagiPenaltyStats -Penalty $p

  $basePeriod='2H'
  try{
    $candidate=[string]$next.penaltyBasePeriod
    if(@('1H','2H','ET1','ET2') -contains $candidate){$basePeriod=$candidate}
    else{
      $candidate=[string]$next.period
      if(@('1H','2H','ET1','ET2') -contains $candidate){$basePeriod=$candidate}
    }
  }catch{}
  Set-SagiProperty -Object $next -Name 'penaltyBasePeriod' -Value $basePeriod
  Set-SagiProperty -Object $next -Name 'penaltyShootout' -Value $p
  Set-SagiProperty -Object $next -Name 'homePen' -Value ([int]$st.homeGoals)
  Set-SagiProperty -Object $next -Name 'awayPen' -Value ([int]$st.awayGoals)

  $simple=[pscustomobject][ordered]@{
    visible=$Visible
    home=[int]$st.homeGoals
    away=[int]$st.awayGoals
    history=@($p.history)
    round=[Math]::Max($st.homeAttempts,$st.awayAttempts)
    suddenDeath=(Test-SagiPenaltySuddenDeath -Penalty $p)
    slots=[Math]::Max(5,[Math]::Max($st.homeAttempts,$st.awayAttempts))
    nextSide=(Get-SagiPenaltyNextSide -Penalty $p)
    finished=[bool]$p.finished
    winner=[string]$p.winner
  }
  Set-SagiProperty -Object $next -Name 'simplePenalty' -Value $simple

  if([bool]$p.started -or @($p.history).Count -gt 0){
    $seconds=0
    try{$seconds=Get-SagiClockSeconds -State $next}catch{}
    Set-SagiProperty -Object $next -Name 'period' -Value 'PEN'
    Set-SagiProperty -Object $next -Name 'clockBase' -Value $seconds
    Set-SagiProperty -Object $next -Name 'clockRunning' -Value $false
    Set-SagiProperty -Object $next -Name 'clockStartedAt' -Value 0
    $clock=[pscustomobject][ordered]@{baseSeconds=$seconds;running=$false;startedAt=$null;period='PEN'}
    Set-SagiProperty -Object $next -Name 'clock' -Value $clock
    Set-SagiProperty -Object $next -Name 'scoreboardVisible' -Value $true
  }
  return $next
}

function Invoke-SagiPenaltyControl {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]
    [ValidateSet('START','HOME_GOAL','HOME_MISS','AWAY_GOAL','AWAY_MISS','UNDO','SHOW','HIDE','TOGGLE','RESET')]
    [string]$Action,
    [ValidateSet('HOME','AWAY')][string]$FirstSide='HOME',
    [ValidateSet(3,5)][int]$Rounds=5,
    [switch]$DryRun
  )

  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $p=Get-SagiPenaltyState -State $state
  $visible=$false
  try{$visible=[bool]$state.simplePenalty.visible}catch{}

  if($DryRun){
    return [pscustomobject]@{
      ok=$true;dryRun=$true;command=('SAGI.PENALTY.'+$Action);
      started=[bool]$p.started;visible=$visible;nextSide=(Get-SagiPenaltyNextSide -Penalty $p)
    }
  }

  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $p=Get-SagiPenaltyState -State $fresh
    $visible=$false
    try{$visible=[bool]$fresh.simplePenalty.visible}catch{}

    if($Action -eq 'RESET'){
      $restore='2H'
      try{
        $candidate=[string]$fresh.penaltyBasePeriod
        if(@('1H','2H','ET1','ET2') -contains $candidate){$restore=$candidate}
      }catch{}
      $next=Copy-SagiJsonObject $fresh
      $empty=[pscustomobject][ordered]@{
        started=$false;rounds=$Rounds;firstSide=$FirstSide;history=@();winner='';finished=$false
      }
      $simple=[pscustomobject][ordered]@{
        visible=$false;home=0;away=0;history=@();round=0;suddenDeath=$false;
        slots=5;nextSide='';finished=$false;winner=''
      }
      Set-SagiProperty -Object $next -Name 'penaltyShootout' -Value $empty
      Set-SagiProperty -Object $next -Name 'simplePenalty' -Value $simple
      Set-SagiProperty -Object $next -Name 'homePen' -Value 0
      Set-SagiProperty -Object $next -Name 'awayPen' -Value 0
      Set-SagiProperty -Object $next -Name 'period' -Value $restore
      $seconds=0
      try{$seconds=Get-SagiClockSeconds -State $next}catch{}
      Set-SagiProperty -Object $next -Name 'clockBase' -Value $seconds
      Set-SagiProperty -Object $next -Name 'clockRunning' -Value $false
      Set-SagiProperty -Object $next -Name 'clockStartedAt' -Value 0
      $clock=[pscustomobject][ordered]@{baseSeconds=$seconds;running=$false;startedAt=$null;period=$restore}
      Set-SagiProperty -Object $next -Name 'clock' -Value $clock
      $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
      return [pscustomobject]@{
        ok=$true;dryRun=$false;command='SAGI.PENALTY.RESET';
        homePen=0;awayPen=0;period=$restore;revision=$ack.revision
      }
    }

    if($Action -eq 'START'){
      if(@($p.history).Count -eq 0){
        Set-SagiProperty -Object $p -Name 'firstSide' -Value $FirstSide
        Set-SagiProperty -Object $p -Name 'rounds' -Value $Rounds
      }
      Set-SagiProperty -Object $p -Name 'started' -Value $true
      $p=Update-SagiPenaltyEvaluation -Penalty $p
      $visible=$true
    }
    elseif($Action -in @('SHOW','HIDE','TOGGLE')){
      if(-not [bool]$p.started -and @($p.history).Count -eq 0){throw 'Start penalty shootout before changing its scoreboard visibility.'}
      if($Action -eq 'SHOW'){
        Set-SagiProperty -Object $p -Name 'started' -Value $true
        $visible=$true
      }elseif($Action -eq 'HIDE'){
        $visible=$false
      }else{
        $visible=-not $visible
      }
    }
    elseif($Action -eq 'UNDO'){
      $hist=@($p.history)
      if($hist.Count -eq 0){throw 'No penalty kick to undo.'}
      $newHistory=@()
      if($hist.Count -gt 1){$newHistory=@($hist[0..($hist.Count-2)])}
      Set-SagiProperty -Object $p -Name 'history' -Value $newHistory
      Set-SagiProperty -Object $p -Name 'started' -Value $true
      $p=Update-SagiPenaltyEvaluation -Penalty $p
    }
    else{
      $side=if($Action.StartsWith('AWAY_')){'AWAY'}else{'HOME'}
      $result=if($Action.EndsWith('_MISS')){'MISS'}else{'GOAL'}
      if(-not [bool]$p.started){
        Set-SagiProperty -Object $p -Name 'started' -Value $true
        Set-SagiProperty -Object $p -Name 'firstSide' -Value $side
        Set-SagiProperty -Object $p -Name 'rounds' -Value $Rounds
      }
      $p=Update-SagiPenaltyEvaluation -Penalty $p
      if([bool]$p.finished){throw 'Penalty shootout is already finished.'}
      $expected=Get-SagiPenaltyNextSide -Penalty $p
      if($side -ne $expected){throw ('Wrong penalty side. Next side is '+$expected+'.')}
      $hist=@($p.history)
      $hist+=,[pscustomobject][ordered]@{
        kickId=('pen|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()+'|'+[Guid]::NewGuid().ToString('N').Substring(0,6))
        side=$side
        result=$result
        at=[DateTime]::UtcNow.ToString('o')
      }
      Set-SagiProperty -Object $p -Name 'history' -Value $hist
      Set-SagiProperty -Object $p -Name 'started' -Value $true
      $p=Update-SagiPenaltyEvaluation -Penalty $p
      $visible=$true
    }

    $next=Set-SagiPenaltyOnState -State $fresh -Penalty $p -Visible:$visible
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next

    # V2.1.1 safety: SHOW/HIDE are explicit and verified after publish.
    # If another live UI briefly republishes an older visibility value, force the requested state once more.
    if($Action -in @('SHOW','HIDE')){
      $targetVisible=($Action -eq 'SHOW')
      try{
        Start-Sleep -Milliseconds 120
        $check=Get-SagiMatchday -BridgeBaseUrl $bridge
        $actual=$false
        try{$actual=[bool]$check.simplePenalty.visible}catch{}
        if($actual -ne $targetVisible){
          $checkPenalty=Get-SagiPenaltyState -State $check
          if($targetVisible){Set-SagiProperty -Object $checkPenalty -Name 'started' -Value $true}
          $retry=Set-SagiPenaltyOnState -State $check -Penalty $checkPenalty -Visible:$targetVisible
          $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $retry
        }
      }catch{}
    }

    $st=Get-SagiPenaltyStats -Penalty $p
    return [pscustomobject]@{
      ok=$true;dryRun=$false;command=('SAGI.PENALTY.'+$Action);
      homePen=[int]$st.homeGoals;awayPen=[int]$st.awayGoals;
      visible=$visible;started=[bool]$p.started;finished=[bool]$p.finished;winner=[string]$p.winner;
      nextSide=(Get-SagiPenaltyNextSide -Penalty $p);
      round=(Get-SagiPenaltyCurrentRound -Penalty $p);
      suddenDeath=(Test-SagiPenaltySuddenDeath -Penalty $p);
      revision=$ack.revision
    }
  }finally{Exit-SagiGoalLock $lock}
}


function Invoke-SagiDisciplineEvent {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('YELLOW','RED')][string]$Type,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)][string]$PlayerId,
    [int]$HoldMs=5000,
    [switch]$DryRun
  )
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $player=Get-SagiRosterPlayer -BridgeBaseUrl $bridge -Side $Side -PlayerId $PlayerId
  if($DryRun){
    return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.EVENT.'+$Type+'.'+$Side);side=$Side;type=$Type;player=$player;holdMs=$HoldMs}
  }
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $team=Get-SagiTeamName -State $fresh -Side $Side
    $fixture='';try{$fixture=[string]$fresh.fixtureKey}catch{}
    $ev=[pscustomobject][ordered]@{
      type=$Type
      side=$Side
      team=$team
      player=[pscustomobject][ordered]@{
        id=[string]$player.id;name=[string]$player.name;number=[string]$player.number;
        position=[string]$player.position;photo=[string]$player.photo
      }
      at=Get-SagiClockText -State $fresh
      eventId=($Type.ToLowerInvariant()+'|'+$fixture+'|'+$Side+'|'+[string]$player.id+'|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
      fixtureKey=$fixture
      sequence=$null
    }
    $next=Copy-SagiJsonObject $fresh
    if($Type -eq 'RED'){
      $hr=0;$ar=0
      try{$hr=[int]$next.homeRedCards}catch{}
      try{$ar=[int]$next.awayRedCards}catch{}
      if($Side -eq 'HOME'){$hr=[Math]::Min(5,$hr+1)}else{$ar=[Math]::Min(5,$ar+1)}
      Set-SagiProperty -Object $next -Name 'homeRedCards' -Value $hr
      Set-SagiProperty -Object $next -Name 'awayRedCards' -Value $ar
    }
    $next=Add-SagiMatchEventLog -State $next -Event $ev -BeforeState $fresh
    Set-SagiProperty -Object $next -Name 'event' -Value $ev
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
    if($HoldMs -gt 0){Start-Sleep -Milliseconds $HoldMs}
    $clear=$null
    try{$clear=Clear-SagiOwnedEvent -BridgeBaseUrl $bridge -EventId ([string]$ev.eventId)}catch{$clear=[pscustomobject]@{ok=$false;error=$_.Exception.Message}}
    $truth=Get-SagiMatchday -BridgeBaseUrl $bridge
    return [pscustomobject][ordered]@{
      ok=$true;dryRun=$false;command=('SAGI.EVENT.'+$Type+'.'+$Side);type=$Type;side=$Side;
      player=[pscustomobject]@{id=$player.id;name=$player.name;number=$player.number};
      score=([string]$truth.homeScore+':'+[string]$truth.awayScore);
      homeRedCards=[int]$truth.homeRedCards;awayRedCards=[int]$truth.awayRedCards;
      revision=$ack.revision;holdMs=$HoldMs;clear=$clear
    }
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiSubstitutionEvent {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)][string]$OffId,
    [Parameter(Mandatory=$true)][string]$OnId,
    [int]$HoldMs=6200,
    [switch]$DryRun
  )
  if($OffId -eq $OnId){throw 'Substitution offId and onId must be different.'}
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $off=Get-SagiRosterPlayer -BridgeBaseUrl $bridge -Side $Side -PlayerId $OffId
  $on=Get-SagiRosterPlayer -BridgeBaseUrl $bridge -Side $Side -PlayerId $OnId
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.SUB.'+$Side);side=$Side;off=$off;on=$on;holdMs=$HoldMs}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $team=Get-SagiTeamName -State $fresh -Side $Side
    $fixture='';try{$fixture=[string]$fresh.fixtureKey}catch{}
    $ev=[pscustomobject][ordered]@{
      type='SUB';side=$Side;team=$team
      off=[pscustomobject][ordered]@{id=[string]$off.id;name=[string]$off.name;number=[string]$off.number;position=[string]$off.position;photo=[string]$off.photo}
      on=[pscustomobject][ordered]@{id=[string]$on.id;name=[string]$on.name;number=[string]$on.number;position=[string]$on.position;photo=[string]$on.photo}
      at=Get-SagiClockText -State $fresh
      eventId=('sub|'+$fixture+'|'+$Side+'|'+[string]$off.id+'|'+[string]$on.id+'|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
      fixtureKey=$fixture
      sequence=$null
    }
    $next=Add-SagiMatchEventLog -State $fresh -Event $ev -BeforeState $fresh
    Set-SagiProperty -Object $next -Name 'event' -Value $ev
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
    if($HoldMs -gt 0){Start-Sleep -Milliseconds $HoldMs}
    $clear=$null
    try{$clear=Clear-SagiOwnedEvent -BridgeBaseUrl $bridge -EventId ([string]$ev.eventId)}catch{$clear=[pscustomobject]@{ok=$false;error=$_.Exception.Message}}
    return [pscustomobject][ordered]@{
      ok=$true;dryRun=$false;command=('SAGI.SUB.'+$Side);side=$Side;
      off=[pscustomobject]@{id=$off.id;name=$off.name;number=$off.number};
      on=[pscustomobject]@{id=$on.id;name=$on.name;number=$on.number};
      revision=$ack.revision;holdMs=$HoldMs;clear=$clear
    }
  }finally{Exit-SagiGoalLock $lock}
}

function Set-SagiClockPaused {
  param($State)
  $next=Copy-SagiJsonObject $State
  $sec=Get-SagiClockSeconds -State $State
  if($next.PSObject.Properties['clockBase']){
    Set-SagiProperty -Object $next -Name 'clockBase' -Value $sec
    Set-SagiProperty -Object $next -Name 'clockRunning' -Value $false
    Set-SagiProperty -Object $next -Name 'clockStartedAt' -Value 0
  }
  try{
    if($next.PSObject.Properties['clock']){
      $clock=Copy-SagiJsonObject $next.clock
      Set-SagiProperty -Object $clock -Name 'baseSeconds' -Value $sec
      Set-SagiProperty -Object $clock -Name 'running' -Value $false
      Set-SagiProperty -Object $clock -Name 'startedAt' -Value $null
      Set-SagiProperty -Object $next -Name 'clock' -Value $clock
    }
  }catch{}
  return $next
}

function Invoke-SagiClockControl {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('START','PAUSE','RESET','SET')][string]$Action,
    [Nullable[int]]$Seconds=$null,
    [switch]$DryRun
  )
  if($Action -eq 'SET'){
    if($null -eq $Seconds){throw 'seconds is required for SAGI.CLOCK.SET.'}
    if([int]$Seconds -lt 0 -or [int]$Seconds -gt 359999){throw 'Clock seconds must be between 0 and 359999.'}
  }
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  if($DryRun){
    return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.CLOCK.'+$Action);seconds=if($null -eq $Seconds){$null}else{[int]$Seconds}}
  }

  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $currentSeconds=Get-SagiClockSeconds -State $fresh
    $currentlyRunning=$false
    try{$currentlyRunning=[bool]$fresh.clock.running}catch{try{$currentlyRunning=[bool]$fresh.clockRunning}catch{}}

    $nextSeconds=$currentSeconds
    $nextRunning=$currentlyRunning
    switch($Action){
      'START' {$nextRunning=$true}
      'PAUSE' {$nextRunning=$false}
      'RESET' {$nextSeconds=0;$nextRunning=$false}
      'SET' {$nextSeconds=[double][int]$Seconds}
    }

    $period='1H'
    try{
      if($fresh.clock -and -not [string]::IsNullOrWhiteSpace([string]$fresh.clock.period)){$period=[string]$fresh.clock.period}
      elseif(-not [string]::IsNullOrWhiteSpace([string]$fresh.period)){$period=[string]$fresh.period}
    }catch{}

    $next=Copy-SagiJsonObject $fresh
    $startedIso=if($nextRunning){[DateTime]::UtcNow.ToString('o')}else{$null}
    $startedMs=if($nextRunning){[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()}else{0}

    Set-SagiProperty -Object $next -Name 'clockBase' -Value $nextSeconds
    Set-SagiProperty -Object $next -Name 'clockRunning' -Value $nextRunning
    Set-SagiProperty -Object $next -Name 'clockStartedAt' -Value $startedMs

    $clock=$null
    try{if($next.clock){$clock=Copy-SagiJsonObject $next.clock}}catch{}
    if($null -eq $clock){$clock=[pscustomobject][ordered]@{}}
    Set-SagiProperty -Object $clock -Name 'baseSeconds' -Value $nextSeconds
    Set-SagiProperty -Object $clock -Name 'running' -Value $nextRunning
    Set-SagiProperty -Object $clock -Name 'startedAt' -Value $startedIso
    Set-SagiProperty -Object $clock -Name 'period' -Value $period
    Set-SagiProperty -Object $next -Name 'clock' -Value $clock

    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
    return [pscustomobject]@{
      ok=$true;dryRun=$false;command=('SAGI.CLOCK.'+$Action);
      seconds=[int][math]::Floor($nextSeconds);running=$nextRunning;period=$period;revision=$ack.revision
    }
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiMatchStateEvent {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HALF_TIME','FULL_TIME')][string]$Type,
    [switch]$DryRun
  )
  $hold=if($Type -eq 'FULL_TIME'){9000}else{6500}
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.MATCH.'+$Type);type=$Type;holdMs=$hold}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $paused=Set-SagiClockPaused -State $fresh
    $fixture='';try{$fixture=[string]$fresh.fixtureKey}catch{}
    $ev=[pscustomobject][ordered]@{
      type=$Type
      home=Get-SagiTeamName -State $fresh -Side HOME
      away=Get-SagiTeamName -State $fresh -Side AWAY
      homeScore=[int]$fresh.homeScore
      awayScore=[int]$fresh.awayScore
      at=Get-SagiClockText -State $fresh
      eventId=($Type.ToLowerInvariant()+'|'+$fixture+'|'+[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
      fixtureKey=$fixture
      sequence=$null
    }
    $next=Add-SagiMatchEventLog -State $paused -Event $ev -BeforeState $fresh
    Set-SagiProperty -Object $next -Name 'event' -Value $ev
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
    if($hold -gt 0){Start-Sleep -Milliseconds $hold}
    $clear=$null
    try{$clear=Clear-SagiOwnedEvent -BridgeBaseUrl $bridge -EventId ([string]$ev.eventId)}catch{$clear=[pscustomobject]@{ok=$false;error=$_.Exception.Message}}
    return [pscustomobject]@{ok=$true;dryRun=$false;command=('SAGI.MATCH.'+$Type);type=$Type;revision=$ack.revision;holdMs=$hold;clear=$clear}
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiPeriodNext {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$GoalConfig,[switch]$DryRun)
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  if(Test-SagiPenaltyActive -State $state){throw 'Match period is locked while penalty shootout is active.'}
  $order=@('1H','2H','ET1','ET2')
  $current='1H'
  # RC2 score bug renders from clock.period. Prefer that live graphics field when present,
  # then fall back to the legacy/top-level period used by UTC status.
  try{
    if($state.clock -and ($order -contains [string]$state.clock.period)){$current=[string]$state.clock.period}
    elseif($order -contains [string]$state.period){$current=[string]$state.period}
  }catch{try{if($order -contains [string]$state.period){$current=[string]$state.period}}catch{}}
  $idx=[Array]::IndexOf($order,$current)
  $next=$order[($idx+1)%$order.Count]
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.MATCH.PERIOD.NEXT';from=$current;to=$next}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    if(Test-SagiPenaltyActive -State $fresh){throw 'Match period is locked while penalty shootout is active.'}
    $current='1H'
    try{
      if($fresh.clock -and ($order -contains [string]$fresh.clock.period)){$current=[string]$fresh.clock.period}
      elseif($order -contains [string]$fresh.period){$current=[string]$fresh.period}
    }catch{try{if($order -contains [string]$fresh.period){$current=[string]$fresh.period}}catch{}}
    $idx=[Array]::IndexOf($order,$current);$next=$order[($idx+1)%$order.Count]
    $stateNext=Copy-SagiJsonObject $fresh
    Set-SagiProperty -Object $stateNext -Name 'period' -Value $next
    Set-SagiProperty -Object $stateNext -Name 'penaltyBasePeriod' -Value $next

    # Keep the RC2 graphics clock contract in lockstep with UTC's top-level period.
    # Re-anchor a running clock at the same elapsed time so changing period never jumps or pauses it.
    $clockSeconds=Get-SagiClockSeconds -State $stateNext
    $clockRunning=$false
    try{$clockRunning=[bool]$stateNext.clock.running}catch{try{$clockRunning=[bool]$stateNext.clockRunning}catch{}}
    $clockNext=[pscustomobject][ordered]@{
      baseSeconds=$clockSeconds
      running=$clockRunning
      startedAt=if($clockRunning){[DateTime]::UtcNow.ToString('o')}else{$null}
      period=$next
    }
    Set-SagiProperty -Object $stateNext -Name 'clock' -Value $clockNext
    Set-SagiProperty -Object $stateNext -Name 'scoreboardVisible' -Value $true
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $stateNext
    return [pscustomobject]@{ok=$true;dryRun=$false;command='SAGI.MATCH.PERIOD.NEXT';from=$current;to=$next;revision=$ack.revision}
  }finally{Exit-SagiGoalLock $lock}
}

function Write-SagiScoreCorrectionBaseline {
  param($Record)
  try{
    $root=Join-Path $env:LOCALAPPDATA 'SAGI\MatchEnginePOC'
    New-Item -ItemType Directory -Force -Path $root|Out-Null
    [IO.File]::WriteAllText((Join-Path $root 'score-correction-last.json'),($Record|ConvertTo-Json -Depth 30 -Compress),[Text.Encoding]::UTF8)
  }catch{}
}

function Invoke-SagiScoreCorrection {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)][ValidateSet('HOME','AWAY')][string]$Side,
    [Parameter(Mandatory=$true)][ValidateSet(-1,1)][int]$Delta,
    [switch]$DryRun
  )
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  if($DryRun){
    $state=Get-SagiMatchday -BridgeBaseUrl $bridge
    if(Test-SagiPenaltyActive -State $state){throw 'Regular score is locked while penalty shootout is active.'}
    $oldH=[int]$state.homeScore;$oldA=[int]$state.awayScore
    $newH=$oldH;$newA=$oldA
    if($Side -eq 'HOME'){$newH=[Math]::Max(0,[Math]::Min(99,$oldH+$Delta))}else{$newA=[Math]::Max(0,[Math]::Min(99,$oldA+$Delta))}
    return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.SCORE.'+$Side+'.'+($(if($Delta -gt 0){'PLUS'}else{'MINUS'})));before=($oldH.ToString()+':'+$oldA);after=($newH.ToString()+':'+$newA)}
  }
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    if(Test-SagiPenaltyActive -State $fresh){throw 'Regular score is locked while penalty shootout is active.'}
    $oldH=[int]$fresh.homeScore;$oldA=[int]$fresh.awayScore;$newH=$oldH;$newA=$oldA
    if($Side -eq 'HOME'){$newH=[Math]::Max(0,[Math]::Min(99,$oldH+$Delta))}else{$newA=[Math]::Max(0,[Math]::Min(99,$oldA+$Delta))}
    $next=Copy-SagiJsonObject $fresh
    Set-SagiProperty -Object $next -Name 'homeScore' -Value $newH
    Set-SagiProperty -Object $next -Name 'awayScore' -Value $newA
    Set-SagiProperty -Object $next -Name 'scoreboardVisible' -Value $true
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next -KnownRemote $fresh
    $fixture='';try{$fixture=[string]$fresh.fixtureKey}catch{}
    Write-SagiScoreCorrectionBaseline ([pscustomobject]@{
      fixtureKey=$fixture;beforeHome=$oldH;beforeAway=$oldA;afterHome=$newH;afterAway=$newA;
      changedAt=[DateTime]::UtcNow.ToString('o')
    })
    return [pscustomobject]@{ok=$true;dryRun=$false;command=('SAGI.SCORE.'+$Side+'.'+($(if($Delta -gt 0){'PLUS'}else{'MINUS'})));before=($oldH.ToString()+':'+$oldA);after=($newH.ToString()+':'+$newA);revision=$ack.revision}
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiMatchQuickControl {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    [Parameter(Mandatory=$true)][ValidateSet('SCOREBOARD_TOGGLE','CLEAR_GRAPHICS','EMERGENCY_MAIN','STOPPAGE_SET')][string]$Action,
    [Nullable[int]]$Minutes=$null,
    [switch]$DryRun
  )
  $bridge=Resolve-SagiBridge -Config $GoalConfig

  if($Action -eq 'STOPPAGE_SET'){
    if($null -eq $Minutes){throw 'minutes is required for stoppage time.'}
    if([int]$Minutes -lt 0 -or [int]$Minutes -gt 30){throw 'Stoppage time must be between 0 and 30 minutes.'}
  }

  if($DryRun){
    return [pscustomobject]@{ok=$true;dryRun=$true;command=('SAGI.QUICK.'+$Action);minutes=if($null -eq $Minutes){$null}else{[int]$Minutes}}
  }

  if($Action -eq 'EMERGENCY_MAIN'){
    # Use the exact proven-fast replay abort/return path for visible rescue.
    $abort=Invoke-SagiReplayAbort -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig
    if(-not $abort.ok){throw 'Emergency return failed.'}

    $revision=$null
    try{
      $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
      $next=Copy-SagiJsonObject $fresh
      Set-SagiProperty -Object $next -Name 'event' -Value $null
      $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
      $revision=$ack.revision
    }catch{
      # Visible rescue already completed; state cleanup is best-effort only.
    }
    return [pscustomobject]@{
      ok=$true;dryRun=$false;command='SAGI.SAFE.MAIN';revision=$revision;
      stopOk=$abort.stopOk;stopError=$abort.stopError;returnRoute=$abort.returnRoute
    }
  }

  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $next=Copy-SagiJsonObject $fresh
    if($Action -eq 'SCOREBOARD_TOGGLE'){
      $visible=$false
      try{$visible=[bool]$fresh.scoreboardVisible}catch{}
      Set-SagiProperty -Object $next -Name 'scoreboardVisible' -Value (-not $visible)
    }elseif($Action -eq 'CLEAR_GRAPHICS'){
      Set-SagiProperty -Object $next -Name 'event' -Value $null
    }elseif($Action -eq 'STOPPAGE_SET'){
      $text=if([int]$Minutes -le 0){''}else{[string][int]$Minutes}
      Set-SagiProperty -Object $next -Name 'stoppageTime' -Value $text
    }
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next -KnownRemote $fresh
    $result=[ordered]@{ok=$true;dryRun=$false;revision=$ack.revision}
    if($Action -eq 'SCOREBOARD_TOGGLE'){
      $result.command='SAGI.SCOREBOARD.TOGGLE'
      $result.visible=[bool]$next.scoreboardVisible
    }elseif($Action -eq 'CLEAR_GRAPHICS'){
      $result.command='SAGI.GRAPHICS.CLEAR_CURRENT'
    }else{
      $result.command='SAGI.MATCH.STOPPAGE.SET'
      $result.minutes=[int]$Minutes
      $result.stoppageTime=[string]$next.stoppageTime
    }
    return [pscustomobject]$result
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiUndoLastEvent {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$GoalConfig,[switch]$DryRun)
  $bridge=Resolve-SagiBridge -Config $GoalConfig
  $state=Get-SagiMatchday -BridgeBaseUrl $bridge
  $log=@();try{$log=@($state.eventLog)}catch{}
  if(-not $log.Count){throw 'No match event available to undo.'}
  $item=$log[0]
  if($DryRun){return [pscustomobject]@{ok=$true;dryRun=$true;command='SAGI.EVENT.UNDO_LAST';eventType=[string]$item.event.type}}
  $lock=$null
  try{
    $lock=Enter-SagiGoalLock -TimeoutMs ([int]$GoalConfig.safety.lockTimeoutMs)
    $fresh=Get-SagiMatchday -BridgeBaseUrl $bridge
    $list=@();try{$list=@($fresh.eventLog)}catch{}
    if(-not $list.Count){throw 'No match event available to undo.'}
    $x=$list[0]
    $next=Copy-SagiJsonObject $fresh
    Set-SagiProperty -Object $next -Name 'homeScore' -Value ([Math]::Max(0,[int]$x.beforeHomeScore))
    Set-SagiProperty -Object $next -Name 'awayScore' -Value ([Math]::Max(0,[int]$x.beforeAwayScore))
    $hr=0;$ar=0
    try{$hr=[int]$x.beforeHomeRed}catch{}
    try{$ar=[int]$x.beforeAwayRed}catch{}
    Set-SagiProperty -Object $next -Name 'homeRedCards' -Value ([Math]::Max(0,$hr))
    Set-SagiProperty -Object $next -Name 'awayRedCards' -Value ([Math]::Max(0,$ar))
    $remaining=@()
    if($list.Count -gt 1){$remaining=@($list[1..($list.Count-1)])}
    Set-SagiProperty -Object $next -Name 'eventLog' -Value $remaining
    Set-SagiProperty -Object $next -Name 'event' -Value $null
    $ack=Publish-SagiMatchday -BridgeBaseUrl $bridge -State $next
    return [pscustomobject]@{
      ok=$true;dryRun=$false;command='SAGI.EVENT.UNDO_LAST';eventType=[string]$x.event.type;
      score=([string]$next.homeScore+':'+[string]$next.awayScore);revision=$ack.revision
    }
  }finally{Exit-SagiGoalLock $lock}
}

function Invoke-SagiSemanticCommand {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][string]$Command,
    [Parameter(Mandatory=$true)]$GoalConfig,
    [Parameter(Mandatory=$true)]$CompanionConfig,
    $Payload=$null,
    [switch]$DryRun
  )

  $cmd=$Command.ToUpperInvariant()
  switch($cmd){
    'SAGI.GOAL.REPLAY.HOME' {
      if(-not $DryRun){try{$null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectEvents1' -Channel 'A' -Label 'select normal replay list before frozen GOAL macro'}catch{}}
      $r=Invoke-SagiGoalMacro -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side HOME -DryRun:$DryRun
      if($r.ok -and -not $DryRun){
        try{$h=Add-SagiGoalReplayToHighlightsBestEffort -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side HOME;Set-SagiProperty -Object $r -Name 'highlightAutoOk' -Value $true;Set-SagiProperty -Object $r -Name 'highlightMarkerId' -Value ([string]$h.marker.id)}
        catch{Set-SagiProperty -Object $r -Name 'highlightAutoOk' -Value $false;Set-SagiProperty -Object $r -Name 'highlightError' -Value $_.Exception.Message}
      }
      return $r
    }
    'SAGI.GOAL.REPLAY.AWAY' {
      if(-not $DryRun){try{$null=Invoke-SagiVmixReplayDirect -CompanionConfig $CompanionConfig -FunctionName 'ReplaySelectEvents1' -Channel 'A' -Label 'select normal replay list before frozen GOAL macro'}catch{}}
      $r=Invoke-SagiGoalMacro -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side AWAY -DryRun:$DryRun
      if($r.ok -and -not $DryRun){
        try{$h=Add-SagiGoalReplayToHighlightsBestEffort -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side AWAY;Set-SagiProperty -Object $r -Name 'highlightAutoOk' -Value $true;Set-SagiProperty -Object $r -Name 'highlightMarkerId' -Value ([string]$h.marker.id)}
        catch{Set-SagiProperty -Object $r -Name 'highlightAutoOk' -Value $false;Set-SagiProperty -Object $r -Name 'highlightError' -Value $_.Exception.Message}
      }
      return $r
    }
    'SAGI.GOAL.CARD.HOME' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required for HOME GOAL player card.'}
      return Invoke-SagiGoalPlayerCard -GoalConfig $GoalConfig -Side HOME -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.GOAL.CARD.AWAY' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required for AWAY GOAL player card.'}
      return Invoke-SagiGoalPlayerCard -GoalConfig $GoalConfig -Side AWAY -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.EVENT.YELLOW.HOME' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required.'}
      return Invoke-SagiDisciplineEvent -GoalConfig $GoalConfig -Type YELLOW -Side HOME -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.EVENT.YELLOW.AWAY' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required.'}
      return Invoke-SagiDisciplineEvent -GoalConfig $GoalConfig -Type YELLOW -Side AWAY -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.EVENT.RED.HOME' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required.'}
      return Invoke-SagiDisciplineEvent -GoalConfig $GoalConfig -Type RED -Side HOME -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.EVENT.RED.AWAY' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.playerId)){throw 'playerId is required.'}
      return Invoke-SagiDisciplineEvent -GoalConfig $GoalConfig -Type RED -Side AWAY -PlayerId ([string]$Payload.playerId) -DryRun:$DryRun
    }
    'SAGI.SUB.HOME' {
      if($null -eq $Payload){throw 'Substitution payload is required.'}
      return Invoke-SagiSubstitutionEvent -GoalConfig $GoalConfig -Side HOME -OffId ([string]$Payload.offId) -OnId ([string]$Payload.onId) -DryRun:$DryRun
    }
    'SAGI.SUB.AWAY' {
      if($null -eq $Payload){throw 'Substitution payload is required.'}
      return Invoke-SagiSubstitutionEvent -GoalConfig $GoalConfig -Side AWAY -OffId ([string]$Payload.offId) -OnId ([string]$Payload.onId) -DryRun:$DryRun
    }
    'SAGI.PENALTY.START' {
      $first='HOME';$rounds=5
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['firstSide'] -and ([string]$Payload.firstSide).ToUpperInvariant() -eq 'AWAY'){$first='AWAY'}
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['rounds'] -and [int]$Payload.rounds -eq 3){$rounds=3}
      return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action START -FirstSide $first -Rounds $rounds -DryRun:$DryRun
    }
    'SAGI.PENALTY.HOME.GOAL' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action HOME_GOAL -DryRun:$DryRun }
    'SAGI.PENALTY.HOME.MISS' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action HOME_MISS -DryRun:$DryRun }
    'SAGI.PENALTY.AWAY.GOAL' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action AWAY_GOAL -DryRun:$DryRun }
    'SAGI.PENALTY.AWAY.MISS' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action AWAY_MISS -DryRun:$DryRun }
    'SAGI.PENALTY.UNDO' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action UNDO -DryRun:$DryRun }
    'SAGI.PENALTY.SHOW' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action SHOW -DryRun:$DryRun }
    'SAGI.PENALTY.HIDE' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action HIDE -DryRun:$DryRun }
    'SAGI.PENALTY.TOGGLE' { return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action TOGGLE -DryRun:$DryRun }
    'SAGI.PENALTY.RESET' {
      $first='HOME';$rounds=5
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['firstSide'] -and ([string]$Payload.firstSide).ToUpperInvariant() -eq 'AWAY'){$first='AWAY'}
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['rounds'] -and [int]$Payload.rounds -eq 3){$rounds=3}
      return Invoke-SagiPenaltyControl -GoalConfig $GoalConfig -Action RESET -FirstSide $first -Rounds $rounds -DryRun:$DryRun
    }
    'SAGI.MATCH.HALF_TIME' { return Invoke-SagiMatchStateEvent -GoalConfig $GoalConfig -Type HALF_TIME -DryRun:$DryRun }
    'SAGI.MATCH.FULL_TIME' { return Invoke-SagiMatchStateEvent -GoalConfig $GoalConfig -Type FULL_TIME -DryRun:$DryRun }
    'SAGI.MATCH.PERIOD.NEXT' { return Invoke-SagiPeriodNext -GoalConfig $GoalConfig -DryRun:$DryRun }
    'SAGI.CLOCK.START' { return Invoke-SagiClockControl -GoalConfig $GoalConfig -Action START -DryRun:$DryRun }
    'SAGI.CLOCK.PAUSE' { return Invoke-SagiClockControl -GoalConfig $GoalConfig -Action PAUSE -DryRun:$DryRun }
    'SAGI.CLOCK.RESET' { return Invoke-SagiClockControl -GoalConfig $GoalConfig -Action RESET -DryRun:$DryRun }
    'SAGI.CLOCK.SET' {
      if($null -eq $Payload -or $null -eq $Payload.PSObject.Properties['seconds']){throw 'seconds is required for SAGI.CLOCK.SET.'}
      return Invoke-SagiClockControl -GoalConfig $GoalConfig -Action SET -Seconds ([int]$Payload.seconds) -DryRun:$DryRun
    }
    'SAGI.REPLAY.LATEST.PLAY' { return Invoke-SagiReplayLatestPlay -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -DryRun:$DryRun }
    'SAGI.REPLAY.GENERATE' {
      $seconds=8
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['seconds']){$seconds=[int]$Payload.seconds}
      return Invoke-SagiReplayGenerate -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Seconds $seconds -DryRun:$DryRun
    }
    'SAGI.REPLAY.HIGHLIGHT.ADD' { return Invoke-SagiReplayAddHighlight -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -DryRun:$DryRun }
    'SAGI.REPLAY.HIGHLIGHT.CAPTURE' {
      $seconds=8
      if($null -ne $Payload -and $null -ne $Payload.PSObject.Properties['seconds']){$seconds=[int]$Payload.seconds}
      return Invoke-SagiReplayCaptureHighlight -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Seconds $seconds -DryRun:$DryRun
    }
    'SAGI.REPLAY.ABORT' { return Invoke-SagiReplayAbort -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -DryRun:$DryRun }
    'SAGI.REPLAY.REFEREE.MARK' { return Invoke-SagiRefereeReplayMark -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -DryRun:$DryRun }
    'SAGI.REPLAY.REFEREE.PLAY' {
      if($null -eq $Payload -or [string]::IsNullOrWhiteSpace([string]$Payload.markerId)){throw 'markerId is required for SAGI.REPLAY.REFEREE.PLAY.'}
      return Invoke-SagiRefereeReplayPlay -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -MarkerId ([string]$Payload.markerId) -DryRun:$DryRun
    }
    'SAGI.REPLAY.REFEREE.LATEST' { return Invoke-SagiLatestRefereeReplay -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -DryRun:$DryRun }
    'SAGI.REPLAY.HIGHLIGHTS.HALF' { return Invoke-SagiHighlightsPlay -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Mode HALF -DryRun:$DryRun }
    'SAGI.REPLAY.HIGHLIGHTS.FULL' { return Invoke-SagiHighlightsPlay -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Mode FULL -DryRun:$DryRun }
    'SAGI.SCOREBOARD.TOGGLE' { return Invoke-SagiMatchQuickControl -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Action SCOREBOARD_TOGGLE -DryRun:$DryRun }
    'SAGI.GRAPHICS.CLEAR_CURRENT' { return Invoke-SagiMatchQuickControl -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Action CLEAR_GRAPHICS -DryRun:$DryRun }
    'SAGI.SAFE.MAIN' { return Invoke-SagiMatchQuickControl -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Action EMERGENCY_MAIN -DryRun:$DryRun }
    'SAGI.MATCH.STOPPAGE.SET' {
      if($null -eq $Payload -or $null -eq $Payload.PSObject.Properties['minutes']){throw 'minutes is required for SAGI.MATCH.STOPPAGE.SET.'}
      return Invoke-SagiMatchQuickControl -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Action STOPPAGE_SET -Minutes ([int]$Payload.minutes) -DryRun:$DryRun
    }
    'SAGI.SCORE.HOME.PLUS' { return Invoke-SagiScoreCorrection -GoalConfig $GoalConfig -Side HOME -Delta 1 -DryRun:$DryRun }
    'SAGI.SCORE.HOME.MINUS' { return Invoke-SagiScoreCorrection -GoalConfig $GoalConfig -Side HOME -Delta -1 -DryRun:$DryRun }
    'SAGI.SCORE.AWAY.PLUS' { return Invoke-SagiScoreCorrection -GoalConfig $GoalConfig -Side AWAY -Delta 1 -DryRun:$DryRun }
    'SAGI.SCORE.AWAY.MINUS' { return Invoke-SagiScoreCorrection -GoalConfig $GoalConfig -Side AWAY -Delta -1 -DryRun:$DryRun }
    'SAGI.EVENT.UNDO_LAST' { return Invoke-SagiUndoLastEvent -GoalConfig $GoalConfig -DryRun:$DryRun }
    'SAGI.GOAL.HOME' { return Invoke-SagiGoalMacro -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side HOME -DryRun:$DryRun }
    'SAGI.GOAL.AWAY' { return Invoke-SagiGoalMacro -GoalConfig $GoalConfig -CompanionConfig $CompanionConfig -Side AWAY -DryRun:$DryRun }
    default { throw ('Unsupported MATCH ENGINE semantic command: '+$Command) }
  }
}

Export-ModuleMember -Function Get-SagiGoalConfig,Resolve-SagiBridge,Get-SagiMatchday,Set-SagiGoalFact,New-SagiGoalEvent,Get-SagiClockSeconds,Get-SagiActiveMatchProject,Get-SagiProjectRoster,Invoke-SagiGoalPlayerCard,Invoke-SagiDisciplineEvent,Invoke-SagiSubstitutionEvent,Invoke-SagiMatchStateEvent,Invoke-SagiPeriodNext,Invoke-SagiClockControl,Invoke-SagiReplayLatestPlay,Invoke-SagiReplayGenerate,Invoke-SagiReplayCaptureHighlight,Invoke-SagiReplayAbort,Invoke-SagiReplayAddHighlight,Invoke-SagiRefereeReplayMark,Invoke-SagiRefereeReplayPlay,Invoke-SagiLatestRefereeReplay,Invoke-SagiHighlightsPlay,Invoke-SagiMatchQuickControl,Invoke-SagiScoreCorrection,Invoke-SagiUndoLastEvent,Invoke-SagiPenaltyControl,Invoke-SagiPrematchFullIntro,Invoke-SagiGoalMacro,Invoke-SagiSemanticCommand
