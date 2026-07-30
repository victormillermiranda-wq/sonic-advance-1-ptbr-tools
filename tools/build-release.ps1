$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $repo 'dist'
$zip = Join-Path $dist 'sonic-advance-1-engine.zip'
$temp = Join-Path $env:TEMP ('sa1_engine_' + [guid]::NewGuid().ToString('N'))

New-Item -ItemType Directory -Force -Path $temp, $dist | Out-Null
foreach ($folder in @('engine','modules','config')) {
    Copy-Item -LiteralPath (Join-Path $repo $folder) -Destination $temp -Recurse -Force
}

if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $temp '*') -DestinationPath $zip -CompressionLevel Optimal

$manifestPath = Join-Path $repo 'manifest.json'
$manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
$manifest.sha256 = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
$manifest | ConvertTo-Json -Depth 8 | Set-Content $manifestPath -Encoding UTF8

Remove-Item $temp -Recurse -Force
Write-Host "Pacote atualizado: $zip"
Write-Host "SHA-256: $($manifest.sha256)"
