@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
title SONIC ADVANCE 1 PT-BR - CONTROLADOR PERMANENTE

set "SA1_BOOTSTRAP=%~f0"
set "SA1_PROJECT_ROOT=%~dp0"
set "SA1_WORK=%~dp0TRABALHO\SONIC_ADVANCE_1_CONTROLADOR"
set "SA1_EMERGENCY=%SA1_WORK%\ULTIMO_FEEDBACK_SONIC_ADVANCE_1.txt"
set "SA1_POINTER=%SA1_WORK%\ULTIMO_RESULTADO.json"
set "SA1_RC=1"

if not exist "%SA1_WORK%" mkdir "%SA1_WORK%" >nul 2>&1

> "%SA1_EMERGENCY%" (
    echo SONIC ADVANCE 1 PT-BR - FEEDBACK DO CONTROLADOR
    echo ============================================================
    echo.
    echo STATUS: INICIALIZANDO
    echo DATA: %DATE% %TIME%
    echo CONTROLADOR: %SA1_BOOTSTRAP%
    echo RAIZ DO PROJETO: %SA1_PROJECT_ROOT%
    echo.
    echo O motor tentara atualizar, reparar, retomar e compilar sozinho.
    echo Este TXT so sera aberto em sucesso final ou falha definitiva.
)

where powershell.exe >nul 2>&1
if errorlevel 1 (
    >> "%SA1_EMERGENCY%" (
        echo.
        echo STATUS: FALHA DEFINITIVA
        echo MOTIVO: Windows PowerShell nao foi encontrado.
    )
    goto :SA1_FINAL
)

set "SA1_BOOTSTRAP_ENV=%SA1_BOOTSTRAP%"
set "SA1_PROJECT_ROOT_ENV=%SA1_PROJECT_ROOT%"
set "SA1_WORK_ENV=%SA1_WORK%"
set "SA1_EMERGENCY_ENV=%SA1_EMERGENCY%"
set "SA1_POINTER_ENV=%SA1_POINTER%"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command ^
  "$self=[IO.File]::ReadAllText($env:SA1_BOOTSTRAP_ENV,[Text.Encoding]::UTF8);" ^
  "$marker=':'+'__SA1_BOOTSTRAP_PS__';" ^
  "$i=$self.LastIndexOf($marker);" ^
  "if($i -lt 0){throw 'Motor bootstrap interno nao encontrado.'};" ^
  "$code=$self.Substring($i+$marker.Length);" ^
  "& ([ScriptBlock]::Create($code))"

set "SA1_RC=%ERRORLEVEL%"

:SA1_FINAL
set "SA1_REPORT=%SA1_EMERGENCY%"
set "SA1_RESULT="

if exist "%SA1_POINTER%" (
    for /f "usebackq delims=" %%L in (`powershell.exe -NoLogo -NoProfile -Command ^
      "try{$j=Get-Content -LiteralPath $env:SA1_POINTER_ENV -Raw|ConvertFrom-Json; if($j.Report){'REPORT='+$j.Report}; if($j.Result){'RESULT='+$j.Result}}catch{}"`) do (
        for /f "tokens=1,* delims==" %%A in ("%%L") do set "SA1_%%A=%%B"
    )
)

if defined SA1_REPORT if exist "%SA1_REPORT%" (
    start "" notepad.exe "%SA1_REPORT%"
) else (
    start "" notepad.exe "%SA1_EMERGENCY%"
)

if "%SA1_RC%"=="0" (
    if defined SA1_RESULT if exist "%SA1_RESULT%" (
        start "" explorer.exe /select,"%SA1_RESULT%"
    ) else (
        start "" explorer.exe /select,"%SA1_REPORT%"
    )
) else (
    start "" explorer.exe /select,"%SA1_REPORT%"
)

echo.
for /L %%S in (7,-1,1) do (
    echo Fechando em %%S...
    timeout /t 1 /nobreak >nul
)

endlocal & exit /b %SA1_RC%

:__SA1_BOOTSTRAP_PS__

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$BootstrapPath = [IO.Path]::GetFullPath($env:SA1_BOOTSTRAP_ENV)
$ProjectRoot = [IO.Path]::GetFullPath($env:SA1_PROJECT_ROOT_ENV)
$WorkRoot = [IO.Path]::GetFullPath($env:SA1_WORK_ENV)
$EmergencyReport = [IO.Path]::GetFullPath($env:SA1_EMERGENCY_ENV)
$PointerPath = [IO.Path]::GetFullPath($env:SA1_POINTER_ENV)

$AppRoot = Join-Path $env:LOCALAPPDATA 'PlanetaSonicTools\sonic-advance-1'
$VersionsRoot = Join-Path $AppRoot 'versions'
$CacheRoot = Join-Path $AppRoot 'cache'
$CurrentFile = Join-Path $AppRoot 'current.txt'
$LastGoodFile = Join-Path $AppRoot 'last_good.txt'
$BootstrapLog = Join-Path $WorkRoot 'bootstrap_silencioso.log'

$RemoteManifestUrl = 'https://raw.githubusercontent.com/victormillermiranda-wq/sonic-advance-1-ptbr-tools/main/manifest.json'
$BundledZip = Join-Path (Split-Path -Parent $BootstrapPath) 'dist\sonic-advance-1-engine.zip'

function Write-Utf8NoBom {
    param([string]$Path, [string]$Text)
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $enc = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($Path, $Text, $enc)
}

function Add-BootLog {
    param([string]$Message)
    Add-Content -LiteralPath $BootstrapLog -Encoding UTF8 -Value (
        '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    )
}

function Read-TextSafe {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        return ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)).Trim()
    }
    return ''
}

function Test-VersionFolder {
    param([string]$Version)
    if ([string]::IsNullOrWhiteSpace($Version)) { return $false }
    $main = Join-Path (Join-Path $VersionsRoot $Version) 'engine\main.ps1'
    return (Test-Path -LiteralPath $main -PathType Leaf)
}

function Install-EngineZip {
    param(
        [Parameter(Mandatory=$true)][string]$ZipPath,
        [Parameter(Mandatory=$true)][string]$Version,
        [Parameter(Mandatory=$true)][string]$ExpectedSha256
    )

    $actual = (Get-FileHash -LiteralPath $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $ExpectedSha256.ToLowerInvariant()) {
        throw "SHA-256 do motor invalido. Esperado: $ExpectedSha256. Obtido: $actual."
    }

    $target = Join-Path $VersionsRoot $Version
    $staging = Join-Path $VersionsRoot ($Version + '.staging')

    if (Test-Path -LiteralPath $staging) {
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $staging | Out-Null

    Expand-Archive -LiteralPath $ZipPath -DestinationPath $staging -Force

    $main = Join-Path $staging 'engine\main.ps1'
    if (-not (Test-Path -LiteralPath $main -PathType Leaf)) {
        throw 'O pacote foi extraido sem engine\main.ps1.'
    }

    $tokens = $null
    $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile($main, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) {
        throw ('Falha de sintaxe em main.ps1: ' + (($errors | ForEach-Object Message) -join ' | '))
    }

    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath $target -Recurse -Force
    }
    Move-Item -LiteralPath $staging -Destination $target
    Write-Utf8NoBom -Path $CurrentFile -Text $Version
    return $target
}

function Get-RemoteManifest {
    try {
        $headers = @{ 'User-Agent' = 'PlanetaSonicTools-SA1' }
        return Invoke-RestMethod -Uri $RemoteManifestUrl -Headers $headers -TimeoutSec 15
    } catch {
        Add-BootLog ('Manifest remoto indisponivel: ' + $_.Exception.Message)
        return $null
    }
}

function Get-EnginePackage {
    param($Manifest)

    $download = Join-Path $CacheRoot ('engine-' + $Manifest.version + '.zip')
    $needsDownload = $true

    if (Test-Path -LiteralPath $download -PathType Leaf) {
        try {
            $hash = (Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($hash -eq ([string]$Manifest.sha256).ToLowerInvariant()) {
                $needsDownload = $false
            }
        } catch {}
    }

    if ($needsDownload) {
        $headers = @{ 'User-Agent' = 'PlanetaSonicTools-SA1' }
        Invoke-WebRequest -Uri ([string]$Manifest.download_url) -Headers $headers -UseBasicParsing -TimeoutSec 60 -OutFile $download
    }

    return $download
}

try {
    New-Item -ItemType Directory -Force -Path $WorkRoot, $AppRoot, $VersionsRoot, $CacheRoot | Out-Null
    Set-Content -LiteralPath $BootstrapLog -Encoding UTF8 -Value (
        'INICIO BOOTSTRAP: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss')
    )

    $required = @(
        (Join-Path $ProjectRoot 'Makefile'),
        (Join-Path $ProjectRoot 'config.mk'),
        (Join-Path $ProjectRoot 'src\game\sa1')
    )
    $missing = @($required | Where-Object { -not (Test-Path -LiteralPath $_) })
    if ($missing.Count -gt 0) {
        throw ("Coloque este BAT na raiz real da decompilacao. Itens ausentes:`r`n" + ($missing -join "`r`n"))
    }

    $current = Read-TextSafe $CurrentFile
    $lastGood = Read-TextSafe $LastGoodFile
    $manifest = Get-RemoteManifest

    if ($null -ne $manifest) {
        $remoteVersion = [string]$manifest.version
        if (-not (Test-VersionFolder $remoteVersion)) {
            Add-BootLog ("Instalando motor remoto $remoteVersion.")
            $zip = Get-EnginePackage -Manifest $manifest
            [void](Install-EngineZip -ZipPath $zip -Version $remoteVersion -ExpectedSha256 ([string]$manifest.sha256))
        }
        $current = $remoteVersion
        Write-Utf8NoBom -Path $CurrentFile -Text $current
    }

    if (-not (Test-VersionFolder $current)) {
        if (Test-Path -LiteralPath $BundledZip -PathType Leaf) {
            $bundledManifest = Join-Path (Split-Path -Parent $BootstrapPath) 'manifest.json'
            if (-not (Test-Path -LiteralPath $bundledManifest)) {
                throw 'Pacote local encontrado, mas manifest.json local esta ausente.'
            }
            $localManifest = Get-Content -LiteralPath $bundledManifest -Raw | ConvertFrom-Json
            $current = [string]$localManifest.version
            [void](Install-EngineZip -ZipPath $BundledZip -Version $current -ExpectedSha256 ([string]$localManifest.sha256))
        } elseif (Test-VersionFolder $lastGood) {
            $current = $lastGood
            Write-Utf8NoBom -Path $CurrentFile -Text $current
        } else {
            throw 'Nenhum motor funcional esta instalado e a atualizacao remota nao foi obtida.'
        }
    }

    $engineMain = Join-Path (Join-Path $VersionsRoot $current) 'engine\main.ps1'
    Add-BootLog ("Executando motor $current.")

    & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $engineMain `
        -ProjectRoot $ProjectRoot `
        -BootstrapPath $BootstrapPath `
        -WorkRoot $WorkRoot `
        -PointerPath $PointerPath

    $engineCode = $LASTEXITCODE

    if ($engineCode -eq 0) {
        Write-Utf8NoBom -Path $LastGoodFile -Text $current
        exit 0
    }

    if ((Test-VersionFolder $lastGood) -and ($lastGood -ne $current)) {
        Add-BootLog ("Motor atual falhou. Retornando automaticamente para $lastGood.")
        $fallbackMain = Join-Path (Join-Path $VersionsRoot $lastGood) 'engine\main.ps1'
        & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $fallbackMain `
            -ProjectRoot $ProjectRoot `
            -BootstrapPath $BootstrapPath `
            -WorkRoot $WorkRoot `
            -PointerPath $PointerPath
        $fallbackCode = $LASTEXITCODE
        if ($fallbackCode -eq 0) {
            Write-Utf8NoBom -Path $CurrentFile -Text $lastGood
            exit 0
        }
    }

    exit $engineCode
}
catch {
    $lines = @(
        'SONIC ADVANCE 1 PT-BR - FEEDBACK DO CONTROLADOR'
        '============================================================'
        ''
        'STATUS: FALHA DEFINITIVA'
        ('DATA: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
        ('CONTROLADOR: {0}' -f $BootstrapPath)
        ('RAIZ DO PROJETO: {0}' -f $ProjectRoot)
        ''
        'CAUSA'
        '-----'
        $_.Exception.Message
        ''
        'O controlador nao alterou a base original.'
        ('LOG SILENCIOSO: {0}' -f $BootstrapLog)
    )
    Set-Content -LiteralPath $EmergencyReport -Encoding UTF8 -Value $lines
    $pointer = [ordered]@{ Report = $EmergencyReport; Result = $null; Status = 'ERRO' }
    $pointer | ConvertTo-Json | Set-Content -LiteralPath $PointerPath -Encoding UTF8
    exit 1
}
