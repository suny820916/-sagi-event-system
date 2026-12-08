param(
  [switch]$HealthOnly,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$module = Join-Path $root 'Sagi.Companion.psm1'
$config = Join-Path $root 'config.json'
$example = Join-Path $root 'config.example.json'

Import-Module $module -Force

if (-not (Test-Path $config)) {
  Copy-Item $example $config
  Write-Host "[SAGI] config.json created. Default CAM1/2/3 map to vMix Input 1/2/3." -ForegroundColor Yellow
}

$cfg = Get-SagiCompanionConfig -Path $config
$health = Test-SagiCompanionHealth -Config $cfg

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " SAGI COMPANION POC V1 - HEALTH" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ("Companion      : " + $(if($health.companionReachable){'OK'}else{'UNREACHABLE'})) -ForegroundColor $(if($health.companionReachable){'Green'}else{'Yellow'})
Write-Host ("vMix Connection: " + $(if($health.vmixConnectionGood){'OK'}elseif($health.vmixConnectionFound){'FOUND BUT NOT READY'}else{'NOT FOUND'})) -ForegroundColor $(if($health.vmixConnectionGood){'Green'}else{'Yellow'})
Write-Host ("vMix Direct    : " + $(if($health.vmixDirectReachable){'OK'}else{'UNREACHABLE'})) -ForegroundColor $(if($health.vmixDirectReachable){'Green'}else{'Yellow'})
if ($health.companionError) { Write-Host ("Companion detail: " + $health.companionError) -ForegroundColor DarkYellow }
if ($health.vmixError) { Write-Host ("vMix detail: " + $health.vmixError) -ForegroundColor DarkYellow }
Write-Host ""

if ($HealthOnly) { exit 0 }

$commands = [ordered]@{
  '1' = 'SAGI.CAM.1'
  '2' = 'SAGI.CAM.2'
  '3' = 'SAGI.CAM.3'
  '4' = 'SAGI.REPLAY.PLAY'
  '5' = 'SAGI.REPLAY.RETURN'
  '6' = 'SAGI.OVERLAY.TEST.ON'
  '7' = 'SAGI.OVERLAY.TEST.OFF'
}

if (-not $DryRun) {
  Write-Host "SIDE-CAR POC ONLY. Score, clock, cards and match state are NOT modified." -ForegroundColor White
  Write-Host "Type TEST to unlock real device control. Any other input exits." -ForegroundColor Yellow
  $unlock = Read-Host "Unlock"
  if ($unlock -ne 'TEST') {
    Write-Host "Not unlocked. Exit." -ForegroundColor Yellow
    exit 0
  }
}

while ($true) {
  Write-Host ""
  Write-Host "1 CAM1   2 CAM2   3 CAM3" -ForegroundColor White
  Write-Host "4 REPLAY LAST   5 RETURN MAIN" -ForegroundColor White
  Write-Host "6 OVERLAY ON    7 OVERLAY OFF" -ForegroundColor White
  Write-Host "H HEALTH        0 EXIT" -ForegroundColor DarkGray
  $pick = (Read-Host "Select").Trim().ToUpperInvariant()
  if ($pick -eq '0') { break }
  if ($pick -eq 'H') {
    $health = Test-SagiCompanionHealth -Config $cfg
    $health | ConvertTo-Json -Depth 6
    continue
  }
  if (-not $commands.Contains($pick)) {
    Write-Host "Invalid selection" -ForegroundColor Yellow
    continue
  }

  $result = Invoke-SagiCommand -Config $cfg -Command $commands[$pick] -DryRun:$DryRun
  $color = if ($result.ok) {'Green'} else {'Red'}
  Write-Host (("[{0}] {1} - route={2} - {3}ms" -f $(if($result.ok){'OK'}else{'FAIL'}), $result.command, $result.route, $result.latencyMs)) -ForegroundColor $color
  if ($result.error) { Write-Host ("detail: " + $result.error) -ForegroundColor DarkYellow }
}
