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

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " SAGI COMPANION FALLBACK TEST" -ForegroundColor Cyan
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
  'SAGI.CAM.1',
  'SAGI.CAM.2',
  'SAGI.CAM.3',
  'SAGI.REPLAY.RETURN'
)

foreach ($cmd in $tests) {
  Write-Host ("Testing " + $cmd + " ...") -ForegroundColor White
  $r = Invoke-SagiCommand -Config $cfg -Command $cmd
  $expected = if ($Mode -eq 'companion') {'companion'} else {'vmix-direct-fallback'}
  if (-not $r.ok -or $r.route -ne $expected) {
    $r | ConvertTo-Json -Depth 5
    throw ("Unexpected route for " + $cmd + ". Expected " + $expected)
  }
  Write-Host (("PASS  route={0}  latency={1}ms" -f $r.route,$r.latencyMs)) -ForegroundColor Green
}

Write-Host ""
Write-Host "ALL FALLBACK ROUTE TESTS PASS" -ForegroundColor Green
