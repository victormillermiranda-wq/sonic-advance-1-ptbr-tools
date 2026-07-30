[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ProjectRoot,
    [Parameter(Mandatory=$true)][string]$BootstrapPath,
    [Parameter(Mandatory=$true)][string]$WorkRoot,
    [Parameter(Mandatory=$true)][string]$PointerPath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version 2.0

$EngineRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'process.ps1')
. (Join-Path $PSScriptRoot 'logging.ps1')
. (Join-Path $PSScriptRoot 'preflight.ps1')
. (Join-Path $PSScriptRoot 'hashing.ps1')
. (Join-Path $PSScriptRoot 'checkpoints.ps1')
. (Join-Path $PSScriptRoot 'reporting.ps1')
. (Join-Path $EngineRoot 'modules\build-sa1.ps1')
. (Join-Path $EngineRoot 'modules\inventory.ps1')
. (Join-Path $EngineRoot 'modules\validate-rom.ps1')

$ProjectRoot = [IO.Path]::GetFullPath($ProjectRoot)
$WorkRoot = [IO.Path]::GetFullPath($WorkRoot)
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$runDir = Join-Path $WorkRoot ("EXECUCAO_{0}" -f $stamp)
$resultDir = Join-Path $runDir 'RESULTADOS'
$logDir = Join-Path $runDir 'LOGS_SILENCIOSOS'
$checkpointDir = Join-Path $runDir 'CHECKPOINTS'
$report = Join-Path $runDir 'RELATORIO_FINAL_SONIC_ADVANCE_1.txt'
$emergency = Join-Path $WorkRoot 'ULTIMO_FEEDBACK_SONIC_ADVANCE_1.txt'
$internalLog = Join-Path $logDir 'MOTOR_INTERNO.log'
$expectedSha1 = Get-Sa1ExpectedHash

try {
    New-Item -ItemType Directory -Force -Path $runDir, $resultDir, $logDir, $checkpointDir | Out-Null

    Set-Content -LiteralPath $emergency -Encoding UTF8 -Value @(
        'SONIC ADVANCE 1 PT-BR - FEEDBACK DO CONTROLADOR'
        '============================================================'
        ''
        'STATUS: PROCESSANDO'
        ('DATA: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
        ('RAIZ: {0}' -f $ProjectRoot)
        ('EXECUCAO: {0}' -f $runDir)
        ''
        'As tentativas internas estao sendo registradas silenciosamente.'
    )

    Set-Content -LiteralPath $internalLog -Encoding UTF8 -Value (
        'INICIO MOTOR: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss')
    )

    Add-InternalLog $internalLog 'Executando pre-flight consolidado.'
    $preflight = Invoke-Preflight -ProjectRoot $ProjectRoot -WorkRoot $WorkRoot
    [void](Save-Checkpoint -Directory $checkpointDir -Name 'PREFLIGHT_OK' -Data @{
        FreeSpaceBytes = $preflight.FreeSpaceBytes
        WslSummary = $preflight.WslSummary
    })

    Add-InternalLog $internalLog 'Gerando inventario local somente leitura.'
    $inventoryCsv = Join-Path $runDir 'INVENTARIO_SA1.csv'
    $inventoryCount = Get-Sa1ProjectInventory -ProjectRoot $ProjectRoot -OutputCsv $inventoryCsv
    [void](Save-Checkpoint -Directory $checkpointDir -Name 'INVENTORY_OK' -Data @{
        Count = $inventoryCount
        Csv = $inventoryCsv
    })

    Add-InternalLog $internalLog 'Iniciando compilacao isolada no WSL.'
    $build = Invoke-Sa1Build `
        -ProjectRoot $ProjectRoot `
        -ResultDirectory $resultDir `
        -LogDirectory $logDir `
        -Stamp $stamp

    if (-not $build.RomPath) {
        $detail = ''
        if ($build.Status.ContainsKey('ERROR_MESSAGE')) {
            $detail = $build.Status['ERROR_MESSAGE']
        }
        throw ('Nenhuma ROM valida foi produzida. ' + $detail)
    }

    Add-InternalLog $internalLog 'Validando artefato real, cabecalho e hashes.'
    $romInfo = Test-GbaRom -Path $build.RomPath -ExpectedSha1 $expectedSha1

    [void](Save-Checkpoint -Directory $checkpointDir -Name 'SA1_ROM_OK' -Data @{
        Path = $romInfo.Path
        SHA1 = $romInfo.SHA1
        SHA256 = $romInfo.SHA256
        Identical = $romInfo.Identical
        Title = $romInfo.Header.Title
        GameCode = $romInfo.Header.GameCode
    })

    $strategy = if ($build.Status.ContainsKey('BUILD_STRATEGY')) { $build.Status['BUILD_STRATEGY'] } else { 'nao informada' }
    $agbccStrategy = if ($build.Status.ContainsKey('AGBCC_STRATEGY')) { $build.Status['AGBCC_STRATEGY'] } else { 'nao informada' }
    $workspace = if ($build.Status.ContainsKey('WORKSPACE')) { $build.Status['WORKSPACE'] } else { 'nao informado' }

    $identityText = if ($romInfo.Identical) {
        'A ROM e byte-identica a referencia europeia conhecida.'
    } else {
        'A ROM e estruturalmente valida, mas o SHA-1 difere da referencia. Isso e esperado apos modificacoes PT-BR.'
    }

    $reportLines = @(
        'SONIC ADVANCE 1 PT-BR - RELATORIO FINAL DO CONTROLADOR'
        '============================================================'
        ''
        'STATUS: SUCESSO'
        ('DATA: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
        ('CONTROLADOR: {0}' -f $BootstrapPath)
        ('RAIZ ORIGINAL PRESERVADA: {0}' -f $ProjectRoot)
        ('EXECUCAO: {0}' -f $runDir)
        ''
        'RESULTADO'
        '---------'
        ('ROM: {0}' -f $romInfo.Path)
        ('TAMANHO: {0} bytes' -f $romInfo.Size)
        ('SHA-1 GERADO: {0}' -f $romInfo.SHA1)
        ('SHA-1 DE REFERENCIA: {0}' -f $romInfo.ExpectedSHA1)
        ('SHA-256: {0}' -f $romInfo.SHA256)
        ('TITULO GBA: {0}' -f $romInfo.Header.Title)
        ('CODIGO DO JOGO: {0}' -f $romInfo.Header.GameCode)
        ('FABRICANTE: {0}' -f $romInfo.Header.MakerCode)
        ''
        $identityText
        ''
        'ESTRATEGIAS UTILIZADAS'
        '----------------------'
        ('BUILD: {0}' -f $strategy)
        ('AGBCC: {0}' -f $agbccStrategy)
        ('WORKSPACE LINUX: {0}' -f $workspace)
        ''
        'SEGURANCA'
        '---------'
        'A decompilacao original foi usada apenas como fonte de leitura.'
        'A compilacao ocorreu numa copia isolada no sistema de arquivos Linux.'
        'Nenhum arquivo original foi substituido.'
        'Antes das futuras alteracoes PT-BR, o controlador criara snapshot e backup versionados.'
        ''
        'ARQUIVOS DE AUDITORIA'
        '---------------------'
        ('INVENTARIO: {0}' -f $inventoryCsv)
        ('CHECKPOINTS: {0}' -f $checkpointDir)
        ('LOGS SILENCIOSOS: {0}' -f $logDir)
    )

    Set-Content -LiteralPath $report -Encoding UTF8 -Value $reportLines
    Copy-Item -LiteralPath $report -Destination $emergency -Force
    Write-FinalPointer -PointerPath $PointerPath -ReportPath $report -ResultPath $romInfo.Path -Status 'SUCESSO'
    exit 0
}
catch {
    $statusFile = Join-Path $resultDir 'STATUS_BUILD_WSL.txt'
    $strategies = @()
    if (Test-Path -LiteralPath $statusFile) {
        $strategies = Get-Content -LiteralPath $statusFile
    }

    $errorLines = @(
        'SONIC ADVANCE 1 PT-BR - RELATORIO FINAL DO CONTROLADOR'
        '============================================================'
        ''
        'STATUS: FALHA DEFINITIVA'
        ('DATA: {0}' -f (Get-Date -Format 'dd/MM/yyyy HH:mm:ss'))
        ('CONTROLADOR: {0}' -f $BootstrapPath)
        ('RAIZ ORIGINAL PRESERVADA: {0}' -f $ProjectRoot)
        ('EXECUCAO: {0}' -f $runDir)
        ''
        'CAUSA RAIZ PROVAVEL'
        '-------------------'
        $_.Exception.Message
        ''
        'ESTADO DAS TENTATIVAS INTERNAS'
        '------------------------------'
        $(if ($strategies.Count -gt 0) { $strategies } else { 'Nenhum status WSL adicional foi produzido.' })
        ''
        'DIAGNOSTICOS CONSOLIDADOS'
        '-------------------------'
        ('LOGS SILENCIOSOS: {0}' -f $logDir)
        ('CHECKPOINTS: {0}' -f $checkpointDir)
        ''
        'A base original nao foi modificada.'
        'Envie somente este TXT no chat.'
    )

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $report) | Out-Null
    Set-Content -LiteralPath $report -Encoding UTF8 -Value $errorLines
    Copy-Item -LiteralPath $report -Destination $emergency -Force
    Write-FinalPointer -PointerPath $PointerPath -ReportPath $report -ResultPath $null -Status 'ERRO'
    exit 1
}
