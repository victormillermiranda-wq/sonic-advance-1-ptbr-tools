Get-Content (Join-Path (Split-Path -Parent $PSScriptRoot) 'manifest.json') -Raw | ConvertFrom-Json | Out-Null
