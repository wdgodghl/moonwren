$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$destination = Join-Path $root ('.tmp/sdk-package-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $destination)
Push-Location (Join-Path $root 'web')
try {
  & npm pack --json --pack-destination $destination *> (Join-Path $destination 'pack.log')
  if ($LASTEXITCODE -ne 0) { Get-Content (Join-Path $destination 'pack.log'); throw 'npm pack failed.' }
} finally { Pop-Location }
$archives = @(Get-ChildItem -LiteralPath $destination -Filter '*.tgz')
if ($archives.Count -ne 1) { throw 'Expected exactly one SDK package.' }
$entries = @(& tar -tzf $archives[0].FullName)
if ($LASTEXITCODE -ne 0 -or @($entries | Where-Object { $_ -notlike 'package/*' -or $_ -match '(^|/)\.\.(/|$)' }).Count) {
  throw 'Invalid SDK archive paths.'
}
$extracted = Join-Path $destination 'extracted'
[void](New-Item -ItemType Directory -Path $extracted)
& tar -xzf $archives[0].FullName -C $extracted
if ($LASTEXITCODE -ne 0) { throw 'Could not extract the SDK archive.' }
& node (Join-Path $PSScriptRoot 'check-web-distribution.mjs') --sdk (Join-Path $extracted 'package')
if ($LASTEXITCODE -ne 0) { throw 'Published SDK shape or runtime verification failed.' }
Write-Host 'Actual npm archive retains licenses and runs its bundled optional modules.'
