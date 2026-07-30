Set-StrictMode -Version 2.0

function Get-FreeSpaceBytes {
    param([string]$Path)
    $root = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))
    $drive = New-Object IO.DriveInfo($root)
    return [int64]$drive.AvailableFreeSpace
}

function Invoke-Preflight {
    param(
        [Parameter(Mandatory=$true)][string]$ProjectRoot,
        [Parameter(Mandatory=$true)][string]$WorkRoot
    )

    $required = @(
        'Makefile',
        'config.mk',
        'graphics.mk',
        'sa1_ldscript.txt',
        'sa1_songs.mk',
        'src\game\sa1',
        'graphics\sa1',
        'data\sa1'
    )

    $missing = New-Object Collections.Generic.List[string]
    foreach ($item in $required) {
        $path = Join-Path $ProjectRoot $item
        if (-not (Test-Path -LiteralPath $path)) {
            [void]$missing.Add($path)
        }
    }

    if ($missing.Count -gt 0) {
        throw ("A raiz nao corresponde ao projeto SAT-R/sa2 com SA1. Ausentes:`r`n" + ($missing -join "`r`n"))
    }

    foreach ($command in @('powershell.exe', 'wsl.exe')) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
            throw "Dependencia Windows ausente: $command"
        }
    }

    $free = Get-FreeSpaceBytes -Path $ProjectRoot
    if ($free -lt 2147483648) {
        throw ('Espaco livre insuficiente. Disponivel: {0:N2} GB. Minimo: 2 GB.' -f ($free / 1GB))
    }

    $wsl = Invoke-WslScript -Script @'
set -u
printf 'WSL_OK\n'
uname -srm
if [ -r /etc/os-release ]; then
  . /etc/os-release
  printf 'DISTRO=%s %s\n' "${ID:-desconhecida}" "${VERSION_ID:-sem_versao}"
fi
exit 0
'@ -TimeoutSeconds 30

    if ($wsl.ExitCode -ne 0 -or $wsl.StdOut -notmatch 'WSL_OK') {
        throw ("WSL nao respondeu corretamente.`r`nSTDOUT:`r`n{0}`r`nSTDERR:`r`n{1}" -f $wsl.StdOut, $wsl.StdErr)
    }

    return [PSCustomObject]@{
        FreeSpaceBytes = $free
        WslSummary = ($wsl.StdOut.Trim())
    }
}
