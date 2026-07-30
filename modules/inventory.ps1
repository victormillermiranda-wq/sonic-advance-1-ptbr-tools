Set-StrictMode -Version 2.0

function Get-Sa1ProjectInventory {
    param(
        [Parameter(Mandatory=$true)][string]$ProjectRoot,
        [Parameter(Mandatory=$true)][string]$OutputCsv
    )

    $excluded = '\\(\.git|TRABALHO|build|out|dist|node_modules|__pycache__)\\'
    $rows = Get-ChildItem -LiteralPath $ProjectRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch $excluded } |
        ForEach-Object {
            $baseUri = New-Object Uri(([IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\') + '\'))
            $fileUri = New-Object Uri($_.FullName)
            $rel = [Uri]::UnescapeDataString($baseUri.MakeRelativeUri($fileUri).ToString()).Replace('/','\')
            $lower = $rel.ToLowerInvariant()
            [PSCustomObject]@{
                Escopo = if ($lower -match '(^|\\)sa1(\\|_|$)') { 'SA1' } elseif ($lower -match 'shared|common') { 'COMPARTILHADO' } else { 'GERAL_OU_OUTRO' }
                Caminho = $rel
                Extensao = $_.Extension.ToLowerInvariant()
                TamanhoBytes = $_.Length
                SHA256 = if ($_.Length -le 16777216) { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash } else { 'NAO_CALCULADO_ARQUIVO_GRANDE' }
            }
        }

    $rows | Sort-Object Escopo, Caminho | Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Encoding UTF8
    return @($rows).Count
}
