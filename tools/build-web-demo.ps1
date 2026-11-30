param(
  [ValidateSet('debug', 'release')] [string]$Profile = 'debug',
  [string]$Destination = 'web'
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
  $arguments = @('build', '--target', 'js')
  if ($Profile -eq 'release') { $arguments += '--release' }
  & moon @arguments cmd/web_demo
  if ($LASTEXITCODE -ne 0) { throw 'Browser build failed.' }
  $artifact = Join-Path $projectRoot "_build/js/$Profile/build/cmd/web_demo/web_demo.js"
  if (-not (Test-Path -LiteralPath $artifact -PathType Leaf)) {
    throw "MoonBit did not produce web_demo.js"
  }
  & "$PSScriptRoot/assemble-web-dist.ps1" -CompiledJavaScript $artifact -Destination $Destination
  Write-Host "Browser demo built at web/index.html"
}
finally {
  Pop-Location
}
