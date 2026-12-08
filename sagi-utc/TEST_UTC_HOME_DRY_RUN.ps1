$ErrorActionPreference='Stop'
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $root 'Invoke-SagiUtcCommand.ps1') -Command 'SAGI.GOAL.REPLAY.HOME' -DryRun
