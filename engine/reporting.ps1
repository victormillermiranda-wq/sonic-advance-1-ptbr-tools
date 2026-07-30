Set-StrictMode -Version 2.0

function Write-FinalPointer {
    param(
        [string]$PointerPath,
        [string]$ReportPath,
        [string]$ResultPath,
        [string]$Status
    )
    $payload = [ordered]@{
        Report = $ReportPath
        Result = $ResultPath
        Status = $Status
        Timestamp = (Get-Date).ToString('o')
    }
    $payload | ConvertTo-Json | Set-Content -LiteralPath $PointerPath -Encoding UTF8
}
