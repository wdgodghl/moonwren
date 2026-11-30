param(
  [Parameter(Mandatory = $true)] [string]$CompiledJavaScript,
  [string]$Destination = 'web'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$web = Join-Path $root 'web'
$output = if ([IO.Path]::IsPathRooted($Destination)) { $Destination } else { Join-Path $root $Destination }
$output = [IO.Path]::GetFullPath($output)
[void](New-Item -ItemType Directory -Path $output -Force)
[void](New-Item -ItemType Directory -Path (Join-Path $output 'THIRD_PARTY_LICENSES') -Force)

$legalFiles = @('LICENSE', 'NOTICE') + @(
  Get-ChildItem (Join-Path $root 'THIRD_PARTY_LICENSES') -File |
    Sort-Object Name | ForEach-Object { "THIRD_PARTY_LICENSES/$($_.Name)" }
)
$sections = foreach ($file in $legalFiles) {
  $text = [IO.File]::ReadAllText((Join-Path $root $file)).Replace("`r`n", "`n").Trim()
  if ($text.Contains('*/')) { throw "Cannot retain $file in a JavaScript comment safely." }
  Copy-Item -LiteralPath (Join-Path $root $file) -Destination (Join-Path $output $file) -Force
  "$file`n$text"
}
$javascript = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $CompiledJavaScript).Path)
$banner = "/*! MoonWren distribution licenses and notices`n`n" + ($sections -join "`n`n") + "`n*/`n"
[IO.File]::WriteAllText((Join-Path $output 'moonwren.js'), $banner + $javascript, [Text.UTF8Encoding]::new($false))

foreach ($file in @('index.html', 'style.css', 'sdk.mjs', 'sdk.d.ts', 'worker.mjs')) {
  $source = [IO.Path]::GetFullPath((Join-Path $web $file))
  $target = [IO.Path]::GetFullPath((Join-Path $output $file))
  if ($source -ne $target) { Copy-Item -LiteralPath $source -Destination $target -Force }
}
& node (Join-Path $PSScriptRoot 'check-web-distribution.mjs') $output
if ($LASTEXITCODE -ne 0) { throw 'Web distribution license verification failed.' }
Write-Host "Web distribution assembled with complete licenses and notices."
