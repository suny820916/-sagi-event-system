param([Parameter(Mandatory=$true)][string]$InstallRoot)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $InstallRoot).Path
# Only uninstall a recognised SAGI install layout; never touch user data dirs.
if (!(Test-Path -LiteralPath (Join-Path $root 'versions')) -or !(Test-Path -LiteralPath (Join-Path $root 'current'))) {
    throw 'NOT_A_SAGI_INSTALL'
}
Remove-Item -LiteralPath $root -Recurse -Force
Write-Output 'uninstalled (user match data / license / config preserved outside install root)'