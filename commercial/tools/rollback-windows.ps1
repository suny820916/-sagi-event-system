param([Parameter(Mandatory=$true)][string]$InstallRoot)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $InstallRoot).Path
$previousFile = Join-Path $root 'previous.txt'
if (!(Test-Path -LiteralPath $previousFile)) { throw 'No previous version recorded; nothing to roll back to.' }
$previousId = ([IO.File]::ReadAllText($previousFile)).Trim()
$target = Join-Path $root ('versions\' + $previousId)
if (!(Test-Path -LiteralPath $target)) { throw "Previous version $previousId is missing on disk." }
$current = Join-Path $root 'current'
$currentId = $null
if (Test-Path -LiteralPath $current) {
    $item = Get-Item -LiteralPath $current -Force
    if ($item.LinkType -ne 'Junction') { throw 'current is not a junction; refusing to rollback.' }
    $currentId = Split-Path -Leaf ($item.Target | Select-Object -First 1)
    [System.IO.Directory]::Delete($current, $false)
}
New-Item -ItemType Junction -Path $current -Target $target | Out-Null
if ($currentId) { [IO.File]::WriteAllText($previousFile, $currentId, [Text.UTF8Encoding]::new($false)) }
Write-Output ("rolled back to " + $previousId)