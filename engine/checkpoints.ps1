Set-StrictMode -Version 2.0

function Save-Checkpoint {
    param(
        [string]$Directory,
        [string]$Name,
        [hashtable]$Data
    )
    New-Item -ItemType Directory -Force -Path $Directory | Out-Null
    $payload = [ordered]@{
        Name = $Name
        Timestamp = (Get-Date).ToString('o')
        Data = $Data
    }
    $path = Join-Path $Directory ($Name + '.json')
    $payload | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding UTF8
    return $path
}
