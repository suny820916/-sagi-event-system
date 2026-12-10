param(
  [int]$Port=28210
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot=Split-Path -Parent $root
$engineRoot=Join-Path $repoRoot 'match-engine-poc'
$companionRoot=Join-Path $repoRoot 'companion-poc'
$panelPath=Join-Path $root 'panel\index.html'

Import-Module (Join-Path $engineRoot 'Sagi.MatchEngine.psm1') -Force
Import-Module (Join-Path $companionRoot 'Sagi.Companion.psm1') -Force

$goalCfgPath=Join-Path $engineRoot 'goal-macro.json'
if(-not (Test-Path $goalCfgPath)){Copy-Item (Join-Path $engineRoot 'goal-macro.example.json') $goalCfgPath}
$companionCfgPath=Join-Path $companionRoot 'config.json'
if(-not (Test-Path $companionCfgPath)){Copy-Item (Join-Path $companionRoot 'config.example.json') $companionCfgPath}

$goal=Get-SagiGoalConfig -Path $goalCfgPath
$companion=Get-SagiCompanionConfig -Path $companionCfgPath
$listener=[System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any,$Port)

function Send-Response($Stream,[int]$Status,[string]$ContentType,[string]$Body){
  $reason=if($Status -eq 200){'OK'}elseif($Status -eq 400){'Bad Request'}elseif($Status -eq 404){'Not Found'}else{'Internal Server Error'}
  $bytes=[Text.Encoding]::UTF8.GetBytes($Body)
  $head="HTTP/1.1 $Status $reason`r`nContent-Type: $ContentType; charset=utf-8`r`nContent-Length: $($bytes.Length)`r`nCache-Control: no-store`r`nConnection: close`r`n`r`n"
  $h=[Text.Encoding]::ASCII.GetBytes($head)
  $Stream.Write($h,0,$h.Length);$Stream.Write($bytes,0,$bytes.Length);$Stream.Flush()
}

function Json($Obj){ return ($Obj|ConvertTo-Json -Depth 50 -Compress) }

function Get-LanIp(){
  try{
    $ips=[System.Net.Dns]::GetHostAddresses([System.Net.Dns]::GetHostName())|Where-Object{$_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and -not $_.IPAddressToString.StartsWith('127.')}
    if($ips){return $ips[0].IPAddressToString}
  }catch{}
  return '127.0.0.1'
}

$listener.Start()
$lanIp=Get-LanIp
$localUrl='http://127.0.0.1:'+$Port
$phoneUrl='http://'+$lanIp+':'+$Port
$urlFile=Join-Path $root '手机地址.txt'
[IO.File]::WriteAllText($urlFile,("SAGI UTC 手机地址`r`n"+$phoneUrl+"`r`n"),[Text.Encoding]::UTF8)
try{Set-Clipboard -Value $phoneUrl}catch{}
Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' SAGI UTC V2.2 FAST · PHONE CONTROL PANEL' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ('Local : '+$localUrl) -ForegroundColor Green
Write-Host ('Phone : '+$phoneUrl) -ForegroundColor Green
Write-Host ('Phone URL saved to: '+$urlFile) -ForegroundColor Cyan
Write-Host 'Phone URL copied to Windows clipboard when available.' -ForegroundColor Cyan
Write-Host 'Keep this window open. Ctrl+C stops UTC.' -ForegroundColor Yellow
Write-Host ''

function Test-SagiFastTcp {
  param(
    [Parameter(Mandatory=$true)][string]$ServerName,
    [Parameter(Mandatory=$true)][int]$EndpointPort,
    [int]$TimeoutMs=180
  )
  $tcp=$null
  try{
    $tcp=[System.Net.Sockets.TcpClient]::new()
    $task=$tcp.ConnectAsync($ServerName,$EndpointPort)
    if($task.Wait([Math]::Max(50,$TimeoutMs)) -and $tcp.Connected){return $true}
  }catch{}finally{
    try{if($null -ne $tcp){$tcp.Close()}}catch{}
  }
  return $false
}

$utcHealthCheckedAt=[DateTime]::MinValue
$utcHealthCompanionOk=$false
$utcHealthVmixOk=$false
$utcHealthTtlMs=5000

try{
  while($true){
    $client=$listener.AcceptTcpClient()
    try{
      $stream=$client.GetStream()
      $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::UTF8,$false,4096,$true)
      $requestLine=$reader.ReadLine()
      if([string]::IsNullOrWhiteSpace($requestLine)){continue}
      $parts=$requestLine.Split(' ')
      $method=$parts[0].ToUpperInvariant()
      $target=$parts[1]
      $path=$target.Split('?')[0]
      $contentLength=0
      while($true){
        $line=$reader.ReadLine()
        if([string]::IsNullOrEmpty($line)){break}
        if($line -match '^Content-Length:\s*(\d+)$'){$contentLength=[int]$Matches[1]}
      }
      $body=''
      if($contentLength -gt 0){
        $buf=New-Object char[] $contentLength
        $read=0
        while($read -lt $contentLength){
          $n=$reader.Read($buf,$read,$contentLength-$read)
          if($n -le 0){break}
          $read+=$n
        }
        $body=-join $buf[0..([Math]::Max(0,$read-1))]
      }

      if($method -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')){
        Send-Response $stream 200 'text/html' ([IO.File]::ReadAllText($panelPath,[Text.Encoding]::UTF8))
        continue
      }

      if($method -eq 'GET' -and $path -eq '/api/status'){
        try{
          $bridge=Resolve-SagiBridge -Config $goal
          $state=Get-SagiMatchday -BridgeBaseUrl $bridge
          # Lightweight status only: do NOT download the full vMix /api XML on every poll.
          # V2.2 FAST: status polling must never hold the single UTC request lane for seconds.
          # Health is informational only, so use short TCP probes and cache for 5 seconds.
          $companionOk=$utcHealthCompanionOk
          $vmixOk=$utcHealthVmixOk
          if((([DateTime]::UtcNow-$utcHealthCheckedAt).TotalMilliseconds) -ge $utcHealthTtlMs){
            $nextCompanionOk=$false
            $nextVmixOk=$false
            try{
              $cu=[Uri]([string]$companion.companionBaseUrl)
              $cp=if($cu.IsDefaultPort){if($cu.Scheme -eq 'https'){443}else{80}}else{$cu.Port}
              $nextCompanionOk=Test-SagiFastTcp -ServerName $cu.Host -EndpointPort $cp -TimeoutMs 180
            }catch{}
            $nextVmixOk=Test-SagiFastTcp -ServerName '127.0.0.1' -EndpointPort 8088 -TimeoutMs 180
            $utcHealthCompanionOk=$nextCompanionOk
            $utcHealthVmixOk=$nextVmixOk
            $utcHealthCheckedAt=[DateTime]::UtcNow
            $companionOk=$utcHealthCompanionOk
            $vmixOk=$utcHealthVmixOk
          }
          $homeName=if($state.home){[string]$state.home}elseif($state.homeShort){[string]$state.homeShort}else{'HOME'}
          $awayName=if($state.away){[string]$state.away}elseif($state.awayShort){[string]$state.awayShort}else{'AWAY'}
          $period='1H';try{$period=[string]$state.period}catch{}
          $homeRed=0;$awayRed=0
          try{$homeRed=[int]$state.homeRedCards}catch{}
          try{$awayRed=[int]$state.awayRedCards}catch{}
          $clockSeconds=0;$clockRunning=$false
          try{$clockSeconds=[int][math]::Floor((Get-SagiClockSeconds -State $state))}catch{}
          try{$clockRunning=[bool]$state.clock.running}catch{try{$clockRunning=[bool]$state.clockRunning}catch{}}
          $clockText=('{0:D2}:{1:D2}' -f ([int][math]::Floor($clockSeconds/60)),([int]($clockSeconds%60)))
          $scoreboardVisible=$false;$stoppageTime=''
          try{$scoreboardVisible=[bool]$state.scoreboardVisible}catch{}
          try{$stoppageTime=[string]$state.stoppageTime}catch{}
          $homePen=0;$awayPen=0;$penaltyStarted=$false;$penaltyVisible=$false
          $penaltyRounds=5;$penaltyFirstSide='HOME';$penaltyHistory=@()
          $penaltyFinished=$false;$penaltyWinner='';$penaltyNextSide=''
          $penaltyRound=1;$penaltySuddenDeath=$false
          try{$homePen=[int]$state.homePen}catch{}
          try{$awayPen=[int]$state.awayPen}catch{}
          try{$penaltyStarted=[bool]$state.penaltyShootout.started}catch{}
          try{$penaltyVisible=[bool]$state.simplePenalty.visible}catch{}
          try{$penaltyRounds=[int]$state.penaltyShootout.rounds}catch{}
          if(@(3,5) -notcontains $penaltyRounds){$penaltyRounds=5}
          try{$penaltyFirstSide=([string]$state.penaltyShootout.firstSide).ToUpperInvariant()}catch{}
          if(@('HOME','AWAY') -notcontains $penaltyFirstSide){$penaltyFirstSide='HOME'}
          try{$penaltyHistory=@($state.penaltyShootout.history)}catch{}
          try{$penaltyFinished=[bool]$state.penaltyShootout.finished}catch{}
          try{$penaltyWinner=[string]$state.penaltyShootout.winner}catch{}
          $penHomeAttempts=0;$penAwayAttempts=0
          foreach($pk in $penaltyHistory){
            $ps=([string]$pk.side).ToUpperInvariant()
            if($ps -eq 'HOME'){$penHomeAttempts++}
            elseif($ps -eq 'AWAY'){$penAwayAttempts++}
          }
          $penaltyRound=[Math]::Min($penHomeAttempts,$penAwayAttempts)+1
          $penaltySuddenDeath=([Math]::Min($penHomeAttempts,$penAwayAttempts) -ge $penaltyRounds -or [Math]::Max($penHomeAttempts,$penAwayAttempts) -gt $penaltyRounds)
          if($penaltyStarted -and -not $penaltyFinished){
            if(($penaltyHistory.Count % 2) -eq 0){$penaltyNextSide=$penaltyFirstSide}
            else{$penaltyNextSide=if($penaltyFirstSide -eq 'HOME'){'AWAY'}else{'HOME'}}
          }

          $undoAvailable=$false;$undoType='';$undoAt='';$undoTeam='';$undoPlayer=''
          try{
            $log=@($state.eventLog)
            if($log.Count -gt 0){
              $undoAvailable=$true
              $ev=$log[0].event
              $undoType=[string]$ev.type
              $undoAt=[string]$ev.at
              $undoTeam=[string]$ev.team
              try{$undoPlayer=[string]$ev.player.name}catch{}
            }
          }catch{}
          $replayMarkers=@()
          $highlightCount=0;$refereeCount=0
          try{
            foreach($m in @($state.sagiReplayWorkflowMarkers)){
              $bound=$false;$highlight=$false;$referee=$false
              try{$bound=[bool]$m.videoBound}catch{}
              try{$highlight=[bool]$m.highlight}catch{}
              try{$referee=[bool]$m.referee}catch{}
              if($bound){
                if($highlight){$highlightCount++}
                if($referee){$refereeCount++}
                if($replayMarkers.Count -lt 12){
                  $replayMarkers+=,[pscustomobject]@{
                    id=[string]$m.id;kind=[string]$m.replayKind;label=[string]$m.label;at=[string]$m.at;
                    score=[string]$m.score;clipSeconds=[int]$m.clipSeconds;highlight=$highlight;referee=$referee;bank=[string]$m.bank
                  }
                }
              }
            }
          }catch{}
          $out=[pscustomobject]@{
            ok=$true;apex=$true;companion=$companionOk;vmix=$vmixOk;
            home=$homeName;away=$awayName;homeScore=[int]$state.homeScore;awayScore=[int]$state.awayScore;
            period=$period;homeRedCards=$homeRed;awayRedCards=$awayRed;
            clockSeconds=$clockSeconds;clockRunning=$clockRunning;clockText=$clockText;
            scoreboardVisible=$scoreboardVisible;stoppageTime=$stoppageTime;
            homePen=$homePen;awayPen=$awayPen;penaltyStarted=$penaltyStarted;penaltyVisible=$penaltyVisible;
            penaltyRounds=$penaltyRounds;penaltyFirstSide=$penaltyFirstSide;penaltyHistory=@($penaltyHistory);
            penaltyFinished=$penaltyFinished;penaltyWinner=$penaltyWinner;penaltyNextSide=$penaltyNextSide;
            penaltyRound=$penaltyRound;penaltySuddenDeath=$penaltySuddenDeath;
            undoAvailable=$undoAvailable;undoType=$undoType;undoAt=$undoAt;undoTeam=$undoTeam;undoPlayer=$undoPlayer;
            replayMarkers=$replayMarkers;highlightCount=$highlightCount;refereeCount=$refereeCount;
            revision=[long]$state.revision
          }
          Send-Response $stream 200 'application/json' (Json $out)
        }catch{
          Send-Response $stream 500 'application/json' (Json ([pscustomobject]@{ok=$false;error=$_.Exception.Message}))
        }
        continue
      }


      if($method -eq 'GET' -and $path -eq '/api/players'){
        try{
          $side='HOME'
          if($target -match '[?&]side=(HOME|AWAY)'){$side=[string]$Matches[1]}
          $bridge=Resolve-SagiBridge -Config $goal
          $roster=Get-SagiProjectRoster -BridgeBaseUrl $bridge -Side $side
          $safePlayers=@($roster.players|ForEach-Object{
            [pscustomobject]@{
              id=[string]$_.id
              name=[string]$_.name
              number=[string]$_.number
              position=[string]$_.position
              squadType=[string]$_.squadType
            }
          })
          Send-Response $stream 200 'application/json' (Json ([pscustomobject]@{ok=$true;side=$side;projectId=$roster.projectId;players=$safePlayers}))
        }catch{
          Send-Response $stream 500 'application/json' (Json ([pscustomobject]@{ok=$false;error=$_.Exception.Message}))
        }
        continue
      }

      if($method -eq 'POST' -and $path -eq '/api/command'){
        try{
          $commandSw=[Diagnostics.Stopwatch]::StartNew()
          $req=$body|ConvertFrom-Json
          $command=[string]$req.command
          $allowed=@(
            'SAGI.PREMATCH.FULL_INTRO',
            'SAGI.GOAL.REPLAY.HOME','SAGI.GOAL.REPLAY.AWAY',
            'SAGI.GOAL.CARD.HOME','SAGI.GOAL.CARD.AWAY',
            'SAGI.EVENT.YELLOW.HOME','SAGI.EVENT.YELLOW.AWAY',
            'SAGI.EVENT.RED.HOME','SAGI.EVENT.RED.AWAY',
            'SAGI.SUB.HOME','SAGI.SUB.AWAY',
            'SAGI.PENALTY.START','SAGI.PENALTY.HOME.GOAL','SAGI.PENALTY.HOME.MISS','SAGI.PENALTY.AWAY.GOAL','SAGI.PENALTY.AWAY.MISS',
            'SAGI.PENALTY.UNDO','SAGI.PENALTY.SHOW','SAGI.PENALTY.HIDE','SAGI.PENALTY.TOGGLE','SAGI.PENALTY.RESET',
            'SAGI.MATCH.HALF_TIME','SAGI.MATCH.FULL_TIME','SAGI.MATCH.PERIOD.NEXT',
            'SAGI.CLOCK.START','SAGI.CLOCK.PAUSE','SAGI.CLOCK.RESET','SAGI.CLOCK.SET',
            'SAGI.REPLAY.LATEST.PLAY','SAGI.REPLAY.GENERATE','SAGI.REPLAY.HIGHLIGHT.ADD','SAGI.REPLAY.HIGHLIGHT.CAPTURE',
            'SAGI.REPLAY.ABORT',
            'SAGI.REPLAY.REFEREE.MARK','SAGI.REPLAY.REFEREE.PLAY','SAGI.REPLAY.REFEREE.LATEST',
            'SAGI.REPLAY.HIGHLIGHTS.HALF','SAGI.REPLAY.HIGHLIGHTS.FULL',
            'SAGI.SCOREBOARD.TOGGLE','SAGI.GRAPHICS.CLEAR_CURRENT','SAGI.SAFE.MAIN','SAGI.MATCH.STOPPAGE.SET',
            'SAGI.SCORE.HOME.PLUS','SAGI.SCORE.HOME.MINUS','SAGI.SCORE.AWAY.PLUS','SAGI.SCORE.AWAY.MINUS',
            'SAGI.EVENT.UNDO_LAST',
            'SAGI.CAM.1','SAGI.CAM.2','SAGI.CAM.3','SAGI.REPLAY.PLAY','SAGI.REPLAY.RETURN'
          )
          if(-not ($allowed -contains $command)){throw 'Unsupported UTC command.'}

          $deviceCommands=@('SAGI.CAM.1','SAGI.CAM.2','SAGI.CAM.3','SAGI.REPLAY.PLAY','SAGI.REPLAY.RETURN')
          if($command -eq 'SAGI.PREMATCH.FULL_INTRO'){
            $introScript=Join-Path $root 'Invoke-SagiPrematchIntro.ps1'
            if(-not (Test-Path -LiteralPath $introScript)){throw 'Prematch intro runner is missing.'}
            $introLock=Join-Path $root 'prematch-intro-running.lock'
            if(Test-Path -LiteralPath $introLock){
              $age=999
              try{$age=([DateTime]::UtcNow-(Get-Item -LiteralPath $introLock).LastWriteTimeUtc).TotalSeconds}catch{}
              if($age -lt 90){throw 'Prematch intro is already running.'}
              try{Remove-Item -LiteralPath $introLock -Force -ErrorAction SilentlyContinue}catch{}
            }
            [IO.File]::WriteAllText(
              $introLock,
              ([pscustomobject]@{status='launching';startedAt=[DateTime]::UtcNow.ToString('o')}|ConvertTo-Json -Compress),
              [Text.Encoding]::UTF8
            )
            try{
              $argLine='-NoLogo -NoProfile -ExecutionPolicy Bypass -File "'+$introScript+'" -Root "'+$root+'"'
              $proc=Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -WindowStyle Hidden -PassThru
              $result=[pscustomobject]@{
                ok=$true;command='SAGI.PREMATCH.FULL_INTRO';started=$true;pid=$proc.Id;
                note='Prematch full intro started in background.'
              }
            }catch{
              try{Remove-Item -LiteralPath $introLock -Force -ErrorAction SilentlyContinue}catch{}
              throw
            }
          }elseif($deviceCommands -contains $command){
            $result=Invoke-SagiCommand -Config $companion -Command $command
          }else{
            $result=Invoke-SagiSemanticCommand -Command $command -GoalConfig $goal -CompanionConfig $companion -Payload $req
          }
          if(-not $result.ok){throw $result.error}
          $commandSw.Stop()
          try{$result|Add-Member -NotePropertyName utcElapsedMs -NotePropertyValue ([int]$commandSw.ElapsedMilliseconds) -Force}catch{}
          Send-Response $stream 200 'application/json' (Json $result)
        }catch{
          Send-Response $stream 500 'application/json' (Json ([pscustomobject]@{ok=$false;error=$_.Exception.Message}))
        }
        continue
      }

      Send-Response $stream 404 'text/plain' 'Not Found'
    }catch{
      try{Send-Response $stream 500 'application/json' (Json ([pscustomobject]@{ok=$false;error=$_.Exception.Message}))}catch{}
    }finally{
      try{$client.Close()}catch{}
    }
  }
}finally{
  $listener.Stop()
}
