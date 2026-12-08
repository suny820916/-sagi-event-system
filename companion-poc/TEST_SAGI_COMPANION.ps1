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
  Write-Host "[SAGI] 已创建 config.json。当前 CAM1/2/3 默认对应 vMix Input 1/2/3。" -ForegroundColor Yellow
}

$cfg = Get-SagiCompanionConfig -Path $config
$health = Test-SagiCompanionHealth -Config $cfg

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " SAGI COMPANION POC V1 · HEALTH" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ("Companion      : " + $(if($health.companionReachable){'OK'}else{'不可达'})) -ForegroundColor $(if($health.companionReachable){'Green'}else{'Yellow'})
Write-Host ("vMix Connection: " + $(if($health.vmixConnectionGood){'OK'}elseif($health.vmixConnectionFound){'已发现但未就绪'}else{'未发现'})) -ForegroundColor $(if($health.vmixConnectionGood){'Green'}else{'Yellow'})
Write-Host ("vMix Direct    : " + $(if($health.vmixDirectReachable){'OK'}else{'不可达'})) -ForegroundColor $(if($health.vmixDirectReachable){'Green'}else{'Yellow'})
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
  Write-Host "这是旁路 POC。不会修改比分、计时、红黄牌或比赛状态。" -ForegroundColor White
  Write-Host "如要允许实际控制，请输入 TEST；其他输入退出。" -ForegroundColor Yellow
  $unlock = Read-Host "解锁"
  if ($unlock -ne 'TEST') {
    Write-Host "未解锁，已退出。" -ForegroundColor Yellow
    exit 0
  }
}

while ($true) {
  Write-Host ""
  Write-Host "1 CAM1   2 CAM2   3 CAM3" -ForegroundColor White
  Write-Host "4 最近回放   5 回主画面" -ForegroundColor White
  Write-Host "6 Overlay开  7 Overlay关" -ForegroundColor White
  Write-Host "H 健康检查   0 退出" -ForegroundColor DarkGray
  $pick = (Read-Host "选择").Trim().ToUpperInvariant()
  if ($pick -eq '0') { break }
  if ($pick -eq 'H') {
    $health = Test-SagiCompanionHealth -Config $cfg
    $health | ConvertTo-Json -Depth 6
    continue
  }
  if (-not $commands.Contains($pick)) {
    Write-Host "无效选择" -ForegroundColor Yellow
    continue
  }

  $result = Invoke-SagiCommand -Config $cfg -Command $commands[$pick] -DryRun:$DryRun
  $color = if ($result.ok) {'Green'} else {'Red'}
  Write-Host (("[{0}] {1} · route={2} · {3}ms" -f $(if($result.ok){'OK'}else{'FAIL'}), $result.command, $result.route, $result.latencyMs)) -ForegroundColor $color
  if ($result.error) { Write-Host ("detail: " + $result.error) -ForegroundColor DarkYellow }
}
