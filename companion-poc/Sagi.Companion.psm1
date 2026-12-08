Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:AllowedVmixFunctions = @(
  'Cut',
  'CutDirect',
  'ReplayPlayLastEventToOutput',
  'OverlayInput1In',
  'OverlayInput1Out'
)

function Get-SagiCompanionConfig {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)][string]$Path)

  if (-not (Test-Path -LiteralPath $Path)) {
    throw "Config not found: $Path"
  }

  $raw = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path), [Text.Encoding]::UTF8)
  $cfg = $raw | ConvertFrom-Json
  if ([string]$cfg.schema -ne 'SAGI_COMPANION_POC_V1') {
    throw "Unsupported config schema: $($cfg.schema)"
  }
  if ([string]::IsNullOrWhiteSpace([string]$cfg.companionBaseUrl)) { throw 'companionBaseUrl is required' }
  if ([string]::IsNullOrWhiteSpace([string]$cfg.vmixApiUrl)) { throw 'vmixApiUrl is required' }
  if ($null -eq $cfg.commands) { throw 'commands are required' }
  return $cfg
}

function Get-SagiCommandConfig {
  param($Config, [string]$Command)
  $p = $Config.commands.PSObject.Properties[$Command]
  if ($null -eq $p) { throw "Unknown SAGI command: $Command" }
  return $p.Value
}

function Invoke-SagiHttp {
  param(
    [Parameter(Mandatory=$true)][string]$Uri,
    [ValidateSet('GET','POST')][string]$Method = 'GET',
    [int]$TimeoutMs = 1500
  )
  $seconds = [Math]::Max(1, [Math]::Ceiling($TimeoutMs / 1000.0))
  return Invoke-WebRequest -UseBasicParsing -Uri $Uri -Method $Method -TimeoutSec $seconds
}

function Test-SagiCompanionHealth {
  [CmdletBinding()]
  param([Parameter(Mandatory=$true)]$Config)

  $base = ([string]$Config.companionBaseUrl).TrimEnd('/')
  $timeout = [int]$Config.timeoutMs
  if ($timeout -le 0) { $timeout = 1500 }

  $result = [ordered]@{
    companionReachable = $false
    vmixConnectionFound = $false
    vmixConnectionGood = $false
    vmixDirectReachable = $false
    companionError = $null
    vmixError = $null
    connections = @()
  }

  try {
    $r = Invoke-SagiHttp -Uri ($base + '/api/connections') -Method GET -TimeoutMs $timeout
    $connections = @($r.Content | ConvertFrom-Json)
    $result.companionReachable = $true
    $result.connections = @($connections | ForEach-Object {
      [ordered]@{
        id = [string]$_.id
        label = [string]$_.label
        moduleId = [string]$_.moduleId
        enabled = [bool]$_.enabled
        category = [string]$_.status.category
        level = [string]$_.status.level
        message = [string]$_.status.message
      }
    })
    foreach ($c in $connections) {
      $moduleId = ([string]$c.moduleId).ToLowerInvariant()
      $label = ([string]$c.label).ToLowerInvariant()
      if ($moduleId.Contains('vmix') -or $label.Contains('vmix')) {
        $result.vmixConnectionFound = $true
        if ([bool]$c.enabled -and (([string]$c.status.level).ToLowerInvariant() -eq 'ok' -or ([string]$c.status.category).ToLowerInvariant() -eq 'good')) {
          $result.vmixConnectionGood = $true
        }
      }
    }
  } catch {
    $result.companionError = $_.Exception.Message
  }

  try {
    $null = Invoke-SagiHttp -Uri ([string]$Config.vmixApiUrl) -Method GET -TimeoutMs $timeout
    $result.vmixDirectReachable = $true
  } catch {
    $result.vmixError = $_.Exception.Message
  }

  return [pscustomobject]$result
}

function Invoke-SagiCompanionPress {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$Config,
    [Parameter(Mandatory=$true)]$CommandConfig
  )

  if ($null -eq $CommandConfig.companion) { throw 'No Companion mapping for command' }
  $page = [int]$CommandConfig.companion.page
  $row = [int]$CommandConfig.companion.row
  $column = [int]$CommandConfig.companion.column
  if ($page -lt 1 -or $row -lt 0 -or $column -lt 0) { throw 'Invalid Companion button location' }

  $base = ([string]$Config.companionBaseUrl).TrimEnd('/')
  $timeout = [int]$Config.timeoutMs
  if ($timeout -le 0) { $timeout = 1500 }
  $uri = "$base/api/location/$page/$row/$column/press"
  $null = Invoke-SagiHttp -Uri $uri -Method POST -TimeoutMs $timeout
  return $uri
}

function Invoke-SagiVmixDirect {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$Config,
    [Parameter(Mandatory=$true)]$Fallback
  )

  $fn = [string]$Fallback.function
  if (-not ($script:AllowedVmixFunctions -contains $fn)) {
    throw "Blocked vMix fallback function: $fn"
  }

  $pairs = New-Object System.Collections.Generic.List[string]
  $pairs.Add('Function=' + [uri]::EscapeDataString($fn))

  $inputValue = [string]$Fallback.input
  if (-not [string]::IsNullOrWhiteSpace($inputValue)) {
    $pairs.Add('Input=' + [uri]::EscapeDataString($inputValue))
  }

  $value = [string]$Fallback.value
  if (-not [string]::IsNullOrWhiteSpace($value)) {
    $pairs.Add('Value=' + [uri]::EscapeDataString($value))
  }

  $base = [string]$Config.vmixApiUrl
  $uri = $base + ($(if ($base.Contains('?')) {'&'} else {'?'})) + ($pairs -join '&')
  $timeout = [int]$Config.timeoutMs
  if ($timeout -le 0) { $timeout = 1500 }
  $null = Invoke-SagiHttp -Uri $uri -Method GET -TimeoutMs $timeout
  return $uri
}

function Invoke-SagiCommand {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)]$Config,
    [Parameter(Mandatory=$true)][string]$Command,
    [switch]$DryRun
  )

  $cmd = Get-SagiCommandConfig -Config $Config -Command $Command
  $id = [Guid]::NewGuid().ToString('N')
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $companionError = $null

  if ($DryRun) {
    $sw.Stop()
    return [pscustomobject][ordered]@{
      ok = $true
      commandId = $id
      command = $Command
      label = [string]$cmd.label
      route = 'dry-run'
      latencyMs = $sw.ElapsedMilliseconds
      fallbackUsed = $false
      error = $null
    }
  }

  try {
    $null = Invoke-SagiCompanionPress -Config $Config -CommandConfig $cmd
    $sw.Stop()
    return [pscustomobject][ordered]@{
      ok = $true
      commandId = $id
      command = $Command
      label = [string]$cmd.label
      route = 'companion'
      latencyMs = $sw.ElapsedMilliseconds
      fallbackUsed = $false
      error = $null
    }
  } catch {
    $companionError = $_.Exception.Message
  }

  $fallbackEnabled = [bool]$Config.fallbackToVmix
  if ($fallbackEnabled -and $null -ne $cmd.fallback) {
    try {
      $null = Invoke-SagiVmixDirect -Config $Config -Fallback $cmd.fallback
      $sw.Stop()
      return [pscustomobject][ordered]@{
        ok = $true
        commandId = $id
        command = $Command
        label = [string]$cmd.label
        route = 'vmix-direct-fallback'
        latencyMs = $sw.ElapsedMilliseconds
        fallbackUsed = $true
        error = $companionError
      }
    } catch {
      $fallbackError = $_.Exception.Message
      $sw.Stop()
      return [pscustomobject][ordered]@{
        ok = $false
        commandId = $id
        command = $Command
        label = [string]$cmd.label
        route = 'failed'
        latencyMs = $sw.ElapsedMilliseconds
        fallbackUsed = $true
        error = ("Companion: " + $companionError + " | vMix fallback: " + $fallbackError)
      }
    }
  }

  $sw.Stop()
  return [pscustomobject][ordered]@{
    ok = $false
    commandId = $id
    command = $Command
    label = [string]$cmd.label
    route = 'failed'
    latencyMs = $sw.ElapsedMilliseconds
    fallbackUsed = $false
    error = $companionError
  }
}

Export-ModuleMember -Function Get-SagiCompanionConfig,Test-SagiCompanionHealth,Invoke-SagiCommand
