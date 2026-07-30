$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'engine\process.ps1')

$result = Invoke-ExternalProcess -FilePath 'cmd.exe' -Arguments @('/d','/c','echo SAIDA_OK & echo ERRO_OK 1>&2 & exit /b 7')
if ($result.ExitCode -ne 7) { throw 'Código de retorno foi misturado com a saída.' }
if ($result.StdOut -notmatch 'SAIDA_OK') { throw 'stdout não foi capturado.' }
if ($result.StdErr -notmatch 'ERRO_OK') { throw 'stderr não foi capturado.' }
Write-Host 'Teste aprovado.'
