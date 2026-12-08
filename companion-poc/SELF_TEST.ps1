$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'Sagi.Companion.psm1') -Force
$cfg = Get-SagiCompanionConfig -Path (Join-Path $root 'config.example.json')

$expected = @(
  'SAGI.CAM.1',
  'SAGI.CAM.2',
  'SAGI.CAM.3',
  'SAGI.REPLAY.PLAY',
  'SAGI.REPLAY.RETURN',
  'SAGI.OVERLAY.TEST.ON',
  'SAGI.OVERLAY.TEST.OFF'
)

foreach ($cmd in $expected) {
  $r = Invoke-SagiCommand -Config $cfg -Command $cmd -DryRun
  if (-not $r.ok -or $r.route -ne 'dry-run') { throw "Dry-run failed: $cmd" }
}
Write-Host "SAGI Companion POC self-test PASS ($($expected.Count) commands)"
