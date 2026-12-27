$ErrorActionPreference = "Stop"
& node (Join-Path $PSScriptRoot "check-conformance-regressions.mjs")
if ($LASTEXITCODE -ne 0) { throw "Cross-backend fixture data is out of sync." }

$root = Split-Path -Parent $PSScriptRoot
$suite = Join-Path $root "conformance/wren-0.4.0"
$cases = Get-ChildItem -LiteralPath $suite -Filter "*.wren" | Sort-Object Name

foreach ($case in $cases) {
  $expectedPath = [System.IO.Path]::ChangeExtension($case.FullName, ".out")
  $expected = [IO.File]::ReadAllLines($expectedPath)
  $actualLines = & moon run cmd/main -- $case.FullName
  if ($LASTEXITCODE -ne 0) {
    throw "MoonWren failed while running $($case.Name)"
  }
  $actual = @($actualLines)
  if (-not [Linq.Enumerable]::SequenceEqual([string[]]$actual, [string[]]$expected, [StringComparer]::Ordinal)) {
    throw "Conformance mismatch in $($case.Name)`nEXPECTED:`n$expected`nACTUAL:`n$actual"
  }
  Write-Host "PASS $($case.Name)"
}
