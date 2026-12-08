param(
  [ValidateSet('companion','fallback')][string]$Mode = 'companion'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'Sagi.Companion.psm1') -Force

$configPath = Join-Path $root 'config.json'
if (-not (Test-Path $configPath)) {
  Copy-Item (Join-Path $root 'config.example.json') $configPath
}
$cfg = Get-SagiCompanionConfig -Path $configPath

function Get-VmixActiveInput {
  param([Parameter(Mandatory=$true)]$Config)
  $seconds = [Math]::Max(1, [Math]::Ceiling(([int]$Config.timeoutMs) / 1000.0))
  $r = Invoke-WebRequest -UseBasicParsing -Uri ([string]$Config.vmixApiUrl) -Method GET -TimeoutSec $seconds
  [xml]$xml = $r.Content
  return [int]$xml.vmix.active
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " SAGI COMPANION FALLBACK TEST V2" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ("MODE: " + $Mode.ToUpperInvariant()) -ForegroundColor Yellow
Write-Host ""

$health = Test-SagiCompanionHealth -Config $cfg
Write-Host ("Companion : " + $(if($health.companionReachable){'REACHABLE'}else{'UNREACHABLE'}))
Write-Host ("vMix API  : " + $(if($health.vmixDirectReachable){'REACHABLE'}else{'UNREACHABLE'}))
Write-Host ""

if ($Mode -eq 'companion' -and -not $health.companionReachable) {
  throw 'Companion HTTP API is not reachable. Enable Settings > Protocols > HTTP API first.'
}
if ($Mode -eq 'fallback' -and $health.companionReachable) {
  throw 'Companion is still reachable. Quit Companion before running fallback mode.'
}
if (-not $health.vmixDirectReachable) {
  throw 'vMix Web API 8088 is not reachable. Keep vMix open and Web Controller/API enabled.'
}

$tests = @(
  [pscustomobject]@{ command='SAGI.CAM.1'; expectedInput=1 },
  [pscustomobject]@{ command='SAGI.CAM.2'; expectedInput=2 },
  [pscustomobject]@{ command='SAGI.CAM.3'; expectedInput=3 },
  [pscustomobject]@{ command='SAGI.REPLAY.RETURN'; expectedInput=1 }
)

foreach ($t in $tests) {
  Write-Host ("Testing " + $t.command + " ...") -ForegroundColor White
  $r = Invoke-SagiCommand -Config $cfg -Command $t.command
  $expectedRoute = if ($Mode -eq 'companion') {'companion'} else {'vmix-direct-fallback'}

  if (-not $r.ok -or $r.route -ne $expectedRoute) {
    $r | ConvertTo-Json -Depth 5
    throw ("Unexpected route for " + $t.command + ". Expected " + $expectedRoute)
  }

  Start-Sleep -Milliseconds 350
  $active = Get-VmixActiveInput -Config $cfg
  if ($active -ne [int]$t.expectedInput) {
    throw ("vMix Program verification failed for " + $t.command + ". Expected active Input " + $t.expectedInput + ", actual " + $active)
  }

  Write-Host (("PASS  route={0}  active={1}  latency={2}ms" -f $r.route,$active,$r.latencyMs)) -ForegroundColor Green
}

Write-Host ""
Write-Host "ALL VERIFIED TESTS PASS" -ForegroundColor Green
