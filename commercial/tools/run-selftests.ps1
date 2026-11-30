param([string]$NodePath = (Join-Path $PSScriptRoot '..\runtime\node.exe'))
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not (Test-Path -LiteralPath $NodePath)) { throw "Node not found: $NodePath (pass -NodePath)" }
$files = Get-ChildItem -Path $root -Recurse -Filter '*-selftest.mjs' | Sort-Object FullName
$fail = 0
foreach ($f in $files) {
    $out = & $NodePath $f.FullName 2>&1
    if ($LASTEXITCODE -ne 0) { $fail++; Write-Output ('FAIL ' + $f.Name); Write-Output ($out | Out-String) }
    else { Write-Output ('PASS ' + $f.Name) }
}
Write-Output ('SELFTESTS ' + ($files.Count - $fail) + '/' + $files.Count + ' PASS')
exit $fail
