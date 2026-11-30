param(
    [Parameter(Mandatory=$true)][string]$AppSource,
    [Parameter(Mandatory=$true)][string]$InstallRoot,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9._-]{1,64}$')][string]$VersionId
)
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $AppSource).Path
$root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallRoot)
$versions = Join-Path $root 'versions'
$target = Join-Path $versions $VersionId
if (Test-Path -LiteralPath $target) { throw "Version $VersionId already installed; choose a new VersionId." }
New-Item -ItemType Directory -Path $versions -Force | Out-Null
Copy-Item -LiteralPath $source -Destination $target -Recurse
$manifest = @{ versionId = $VersionId; installedAt = (Get-Date).ToUniversalTime().ToString('o') } | ConvertTo-Json
[IO.File]::WriteAllText((Join-Path $target 'install-manifest.json'), $manifest, [Text.UTF8Encoding]::new($false))
$current = Join-Path $root 'current'
$previousId = $null
if (Test-Path -LiteralPath $current) {
    $item = Get-Item -LiteralPath $current -Force
    if ($item.LinkType -ne 'Junction') { throw 'current exists and is not a junction; refusing to overwrite.' }
    $previousId = Split-Path -Leaf ($item.Target | Select-Object -First 1)
    [System.IO.Directory]::Delete($current, $false)
}
New-Item -ItemType Junction -Path $current -Target $target | Out-Null
if ($previousId) { [IO.File]::WriteAllText((Join-Path $root 'previous.txt'), $previousId, [Text.UTF8Encoding]::new($false)) }
@'
@echo off
start "" powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "%~dp0current\launch-windows.ps1"
'@ | Set-Content -LiteralPath (Join-Path $root 'Start SAGI Broadcast.cmd') -Encoding ASCII
Write-Output ("installed " + $VersionId + " previous=" + $(if ($previousId) { $previousId } else { 'none' }))