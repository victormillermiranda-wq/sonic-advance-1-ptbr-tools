Set-StrictMode -Version 2.0

function Get-GbaHeader {
    param([Parameter(Mandatory=$true)][string]$Path)

    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 192) {
        throw 'Arquivo pequeno demais para conter um cabecalho GBA.'
    }

    $ascii = [Text.Encoding]::ASCII
    return [PSCustomObject]@{
        Title = $ascii.GetString($bytes, 0xA0, 12).Trim([char]0, [char]32)
        GameCode = $ascii.GetString($bytes, 0xAC, 4).Trim([char]0, [char]32)
        MakerCode = $ascii.GetString($bytes, 0xB0, 2).Trim([char]0, [char]32)
        FixedValue = [int]$bytes[0xB2]
        HeaderChecksum = [int]$bytes[0xBD]
    }
}

function Test-GbaRom {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$ExpectedSha1
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "ROM gerada nao encontrada: $Path"
    }

    $file = Get-Item -LiteralPath $Path
    if ($file.Length -lt 1048576 -or $file.Length -gt 33554432) {
        throw "Tamanho de ROM GBA fora da faixa plausivel: $($file.Length) bytes."
    }

    $header = Get-GbaHeader -Path $Path
    if ($header.FixedValue -ne 0x96) {
        throw ('Valor fixo do cabecalho GBA invalido: 0x{0:X2}' -f $header.FixedValue)
    }
    if ($header.Title -notmatch '^SONIC ADVANC') {
        throw "Titulo inesperado no cabecalho: $($header.Title)"
    }
    if ($header.GameCode -ne 'ASOP') {
        throw "Codigo de jogo inesperado para SA1 Europa: $($header.GameCode)"
    }

    $sha1 = (Get-FileHash -LiteralPath $Path -Algorithm SHA1).Hash.ToUpperInvariant()
    $sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()

    return [PSCustomObject]@{
        Path = $file.FullName
        Size = [int64]$file.Length
        SHA1 = $sha1
        SHA256 = $sha256
        ExpectedSHA1 = $ExpectedSha1
        Identical = ($sha1 -eq $ExpectedSha1)
        Header = $header
    }
}
