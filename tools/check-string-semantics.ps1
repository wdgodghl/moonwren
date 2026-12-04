param([Parameter(Mandatory = $true)] [string]$WrenRoot)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$reference = (Resolve-Path -LiteralPath $WrenRoot).Path
$build = Join-Path $root '.tmp/string-reference'
[void](New-Item -ItemType Directory -Path $build -Force)
$name = if ($IsWindows) { 'reference.exe' } else { 'reference' }
$sources = @(Get-ChildItem "$reference/src/vm" -Filter '*.c' | ForEach-Object FullName) +
  @(Get-ChildItem "$reference/src/optional" -Filter '*.c' | ForEach-Object FullName)
Push-Location $build
try {
  & gcc -save-temps=obj -O2 "-I$reference/src/include" "-I$reference/src/vm" `
    "-I$reference/src/optional" "$root/conformance/embedding/string-reference.c" @sources -lm -o $name
  if ($LASTEXITCODE -ne 0) { throw 'Could not build the official Wren string reference.' }
} finally { Pop-Location }
& node "$PSScriptRoot/check-string-semantics.mjs" --official (Join-Path $build $name) --allocator-probes true
if ($LASTEXITCODE -ne 0) { throw 'String differential failed.' }
