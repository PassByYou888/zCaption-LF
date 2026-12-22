param(
  [string]$Endpoint = '',
  [switch]$Background,
  [string]$LogFile = ''
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Script = Join-Path $Root 'caption_lf_service.py'
$Py = $env:CAPTION_LF_PYTHON
if (-not $Py) {
  foreach ($c in @((Join-Path $env:SystemDrive 'Python314\python.exe'), (Join-Path $env:SystemDrive 'Python313\python.exe'), (Join-Path $env:SystemDrive 'Python312\python.exe'), (Join-Path $env:SystemDrive 'Python311\python.exe'))) {
    if (Test-Path -LiteralPath $c) { $Py = $c; break }
  }
}
if (-not $Py) { throw 'python.exe not found (set CAPTION_LF_PYTHON)' }
$argsList = @('-X', 'utf8', $Script)
if ($Endpoint) { $argsList += @('--endpoint', $Endpoint) }
if (-not $LogFile) { $LogFile = Join-Path $Root 'logs\caption_service_stdout.log' }
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
if ($Background) {
  $p = Start-Process -FilePath $Py -ArgumentList $argsList -WorkingDirectory $Root -WindowStyle Hidden -PassThru -RedirectStandardOutput $LogFile -RedirectStandardError ($LogFile -replace '\.log$', '_err.log')
  Write-Output "started pid=$($p.Id) log=$LogFile"
} else {
  & $Py @argsList
}