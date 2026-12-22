param(
  [string]$Lazbuild = '',
  [switch]$Clean
)
# Build the three Pascal LCL/FPC demos with Lazarus lazbuild.
# Outputs go to Binary\_1503_zCaption_CLI.exe, _1504_zCaption_Studio.exe and _1505_zCaption_Compare.exe.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not $Lazbuild) {
  if ($env:LAZBUILD) { $Lazbuild = $env:LAZBUILD }
  elseif (Get-Command lazbuild -ErrorAction SilentlyContinue) { $Lazbuild = (Get-Command lazbuild).Source }
  elseif (Test-Path -LiteralPath (Join-Path $env:SystemDrive 'lazarus\lazbuild.exe')) { $Lazbuild = Join-Path $env:SystemDrive 'lazarus\lazbuild.exe' }
  else { throw 'lazbuild not found: install Lazarus/FPC and pass -Lazbuild <path>' }
}
$projects = @(
  'demos\_1503_zCaption_CLI\zCaption_CLI.lpi',
  'demos\_1504_zCaption_Studio\zCaption_Studio.lpi',
  'demos\_1505_zCaption_Compare\zCaption_Compare.lpi'
)
New-Item -ItemType Directory -Force -Path (Join-Path $Root 'Binary') | Out-Null
foreach ($p in $projects) {
  $lpi = Join-Path $Root $p
  Write-Output "== Building $p"
  & $Lazbuild $lpi
  if ($LASTEXITCODE -ne 0) { throw "Build failed ($LASTEXITCODE): $p" }
}
$runtime = @('LingoFuse64.dll', 'z_ipc_64.dll', 'mimalloc64.dll', 'mimalloc-redirect.dll')
foreach ($name in $runtime) {
  $src = Join-Path $Root ('deploy\' + $name)
  $dst = Join-Path $Root ('Binary\' + $name)
  if ((Test-Path -LiteralPath $src) -and (-not (Test-Path -LiteralPath $dst))) { Copy-Item -LiteralPath $src -Destination $dst -Force }
}
foreach ($name in @('_1503_zCaption_CLI.exe', '_1504_zCaption_Studio.exe', '_1505_zCaption_Compare.exe')) {
  $exe = Join-Path $Root ('Binary\' + $name)
  if (-not (Test-Path -LiteralPath $exe)) { throw "Expected output missing: $exe" }
  $item = Get-Item -LiteralPath $exe
  Write-Output ("Built {0} ({1:N0} bytes)" -f $name, $item.Length)
}
Write-Output 'All demos built. Run scripts\fetch_runtime.ps1 first if Binary\ lacks the four DLLs.'