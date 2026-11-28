param([Parameter(Mandatory = $true)] [string]$WrenRoot)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$reference = (Resolve-Path -LiteralPath $WrenRoot).Path
$fixtures = Join-Path $root 'conformance/embedding'
$build = Join-Path $root '.tmp/fiber-host-reference'
[void](New-Item -ItemType Directory -Path $build -Force)
$executableName = if ($IsWindows) { 'reference.exe' } else { 'reference' }
$executable = Join-Path $build $executableName
$sources = @(Get-ChildItem "$reference/src/vm" -Filter '*.c' | ForEach-Object FullName) +
  @(Get-ChildItem "$reference/src/optional" -Filter '*.c' | ForEach-Object FullName)
Push-Location $build
try {
  & gcc -save-temps=obj -O2 "-I$reference/src/include" "-I$reference/src/vm" `
    "-I$reference/src/optional" "$fixtures/fiber-host-reference.c" @sources -lm -o $executableName
  if ($LASTEXITCODE -ne 0) { throw 'Could not build the official Wren host reference.' }
} finally { Pop-Location }

$cases = @(
  @{ Name = 'root'; Arguments = @('root') },
  @{ Name = 'nested'; Arguments = @('inner') },
  @{ Name = 'protected'; Arguments = @('worker') },
  @{ Name = 'host-function'; Arguments = @('Saved', 'work') }
)
foreach ($case in $cases) {
  $arguments = $case.Arguments
  $source = [IO.File]::ReadAllText((Join-Path $fixtures "$($case.Name).wren"))
  $actual = ($source | & $executable @arguments) -join "`n"
  if ($LASTEXITCODE -ne 0) { throw "Reference host failed for $($case.Name)." }
  $expected = [IO.File]::ReadAllText((Join-Path $fixtures "$($case.Name).out")).Replace("`r`n", "`n").TrimEnd("`n")
  if ($actual.TrimEnd("`r", "`n") -cne $expected) {
    throw "Reference host output mismatch for $($case.Name)."
  }
  Write-Host "REFERENCE HOST PASS $($case.Name)"
}
