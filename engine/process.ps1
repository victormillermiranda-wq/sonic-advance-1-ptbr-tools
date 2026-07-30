Set-StrictMode -Version 2.0

function Quote-WindowsArgument {
    param([AllowEmptyString()][string]$Value)
    if ($null -eq $Value) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }

    $result = '"'
    $slashes = 0
    foreach ($ch in $Value.ToCharArray()) {
        if ($ch -eq '\') {
            $slashes++
            continue
        }
        if ($ch -eq '"') {
            $result += ('\' * (($slashes * 2) + 1)) + '"'
            $slashes = 0
            continue
        }
        if ($slashes -gt 0) {
            $result += ('\' * $slashes)
            $slashes = 0
        }
        $result += $ch
    }
    if ($slashes -gt 0) {
        $result += ('\' * ($slashes * 2))
    }
    return $result + '"'
}

function Invoke-ExternalProcess {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$Arguments = @(),
        [string]$WorkingDirectory = '',
        [string]$StandardInput = '',
        [int]$TimeoutSeconds = 0
    )

    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.Arguments = (($Arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' ')
    if ($WorkingDirectory) { $psi.WorkingDirectory = $WorkingDirectory }

    $process = New-Object Diagnostics.Process
    $process.StartInfo = $psi

    $stdout = New-Object Text.StringBuilder
    $stderr = New-Object Text.StringBuilder

    $outHandler = [Diagnostics.DataReceivedEventHandler]{
        param($sender, $eventArgs)
        if ($null -ne $eventArgs.Data) { [void]$stdout.AppendLine($eventArgs.Data) }
    }
    $errHandler = [Diagnostics.DataReceivedEventHandler]{
        param($sender, $eventArgs)
        if ($null -ne $eventArgs.Data) { [void]$stderr.AppendLine($eventArgs.Data) }
    }

    $process.add_OutputDataReceived($outHandler)
    $process.add_ErrorDataReceived($errHandler)

    if (-not $process.Start()) {
        throw "Nao foi possivel iniciar: $FilePath"
    }

    $process.BeginOutputReadLine()
    $process.BeginErrorReadLine()

    if ($StandardInput) {
        $process.StandardInput.Write($StandardInput)
    }
    $process.StandardInput.Close()

    if ($TimeoutSeconds -gt 0) {
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch {}
            throw "Tempo limite excedido ao executar $FilePath."
        }
    } else {
        $process.WaitForExit()
    }

    $process.WaitForExit()

    return [PSCustomObject]@{
        ExitCode = [int]$process.ExitCode
        StdOut = $stdout.ToString()
        StdErr = $stderr.ToString()
        Command = ($FilePath + ' ' + $psi.Arguments)
    }
}

function Invoke-WslScript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Script,
        [int]$TimeoutSeconds = 0
    )

    return Invoke-ExternalProcess `
        -FilePath 'wsl.exe' `
        -Arguments @('-e', 'bash', '-s', '--') `
        -StandardInput $Script `
        -TimeoutSeconds $TimeoutSeconds
}
