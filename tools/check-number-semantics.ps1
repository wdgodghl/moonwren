param([Parameter(Mandatory = $true)] [string]$WrenRoot)

$ErrorActionPreference = 'Stop'
if ($IsWindows) {
  throw 'Run the full numeric reference gate on Linux (as in CI); Windows libc has different subnormal strtod behavior.'
}
$root = Split-Path -Parent $PSScriptRoot
$reference = (Resolve-Path -LiteralPath $WrenRoot).Path
$build = Join-Path $root '.tmp/number-reference'
[void](New-Item -ItemType Directory -Path $build -Force)
$sources = @(Get-ChildItem "$reference/src/vm" -Filter '*.c' | ForEach-Object FullName) +
  @(Get-ChildItem "$reference/src/optional" -Filter '*.c' | ForEach-Object FullName)
Push-Location $build
try {
  & gcc -save-temps=obj -O2 -DWREN_NAN_TAGGING=0 "-I$reference/src/include" `
    "-I$reference/src/vm" "-I$reference/src/optional" `
    "$root/conformance/embedding/string-reference.c" @sources -lm -o reference
  if ($LASTEXITCODE -ne 0) { throw 'Could not build the official Wren numeric reference.' }
} finally { Pop-Location }
& node "$PSScriptRoot/check-number-semantics.mjs" --official (Join-Path $build 'reference')
if ($LASTEXITCODE -ne 0) { throw 'Numeric differential failed.' }
