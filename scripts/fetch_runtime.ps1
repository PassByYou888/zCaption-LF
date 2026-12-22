param(
  [string]$Source = '',
  [switch]$Force
)
# Copy the LingoFuse native runtime DLLs into deploy\ and Binary\.
# The DLLs are not distributed in this repository.
# Usage: .\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
#        or set the LINGOFUSE_BIN environment variable first.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$names = @('LingoFuse64.dll', 'z_ipc_64.dll', 'mimalloc64.dll', 'mimalloc-redirect.dll')
if (-not $Source) { $Source = $env:LINGOFUSE_BIN }
if (-not $Source) {
  throw 'Pass -Source <LingoFuse binary directory> or set LINGOFUSE_BIN (a directory that contains LingoFuse64.dll, z_ipc_64.dll, mimalloc64.dll, mimalloc-redirect.dll).'
}
if (-not (Test-Path -LiteralPath $Source)) { throw "Source directory not found: $Source" }
$deploy = Join-Path $Root 'deploy'
$binary = Join-Path $Root 'Binary'
New-Item -ItemType Directory -Force -Path $deploy, $binary | Out-Null
foreach ($name in $names) {
  $src = Join-Path $Source $name
  if (-not (Test-Path -LiteralPath $src)) { throw "Missing runtime file: $src" }
  foreach ($dir in @($deploy, $binary)) {
    $dst = Join-Path $dir $name
    if ($Force -or -not (Test-Path -LiteralPath $dst)) {
      Copy-Item -LiteralPath $src -Destination $dst -Force
    }
  }
}
Write-Output "Runtime ready: $($names -join ', ') -> deploy\ and Binary\"
Write-Output 'The Python service also reads deploy\ (vendor\lingofuse is importable without it).'