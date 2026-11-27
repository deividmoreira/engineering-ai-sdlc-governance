<#
.SYNOPSIS
  Executa um hook .sh no Windows sem depender da associacao de arquivo do .sh.

.DESCRIPTION
  Invocar o .sh diretamente no Windows faz o sistema abri-lo pela associacao de
  arquivo (git-bash/mintty), criando uma janela nova por chamada e sem repassar o
  stdin JSON do hook - o script fica preso esperando entrada e as janelas se
  acumulam. Este wrapper localiza o bash do Git for Windows, executa o script
  oculto (sem janela), repassa o stdin e devolve stdout/stderr/exit code.

  Fail-open: se o bash nao for encontrado ou o wrapper falhar, sai com 0 para
  nao bloquear a ferramenta (os guards sao consultivos). Ver
  docs/adr/0012-suporte-windows-hooks.md.

  Override opcional do bash: variavel de ambiente HOOK_BASH.

  Diagnostico: avisos de "bash nao encontrado" e de timeout sao gravados em
  texto plano (sem payload do hook) em "%USERPROFILE%\.1flow\hooks-windows.log",
  alem de stderr - use isso para depurar sem precisar reproduzir o problema.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .github/hooks/run-hook.ps1 .github/hooks/pre-tool-use-guard-dispatcher.sh -MaxSeconds 28
#>
param(
  [Parameter(Mandatory = $true, Position = 0)][string]$Script,
  [int]$MaxSeconds = 55
)

$ErrorActionPreference = 'Stop'

function Write-DiagnosticLog {
  param([string]$Message)
  try {
    $logDir = Join-Path $env:USERPROFILE '.1flow'
    if (-not (Test-Path -LiteralPath $logDir)) {
      New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    $logFile = Join-Path $logDir 'hooks-windows.log'
    $timestamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    Add-Content -LiteralPath $logFile -Value "[$timestamp] $Message" -Encoding UTF8
  }
  catch {
    # Diagnostico e best-effort; nunca deve interferir no fail-open do wrapper.
  }
}

function Find-GitBash {
  $candidates = @()
  if ($env:HOOK_BASH) { $candidates += $env:HOOK_BASH }

  $git = Get-Command git.exe -ErrorAction SilentlyContinue
  if ($git) {
    # <root>\cmd\git.exe ou <root>\bin\git.exe ou <root>\mingw64\bin\git.exe
    $dir = Split-Path $git.Source -Parent
    foreach ($up in 1..3) {
      $candidates += (Join-Path $dir 'bin\bash.exe')
      $dir = Split-Path $dir -Parent
      if (-not $dir) { break }
    }
  }

  foreach ($reg in 'HKLM:\SOFTWARE\GitForWindows', 'HKCU:\SOFTWARE\GitForWindows') {
    $p = (Get-ItemProperty $reg -ErrorAction SilentlyContinue).InstallPath
    if ($p) { $candidates += (Join-Path $p 'bin\bash.exe') }
  }

  if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'Git\bin\bash.exe') }
  if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\bash.exe') }

  foreach ($c in $candidates) {
    # Nunca usar o bash do WSL (System32), que nao enxerga o repositorio da mesma forma.
    if ($c -and ($c -notlike "*\System32\*") -and (Test-Path -LiteralPath $c -PathType Leaf)) { return $c }
  }
  return $null
}

try {
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [Console]::OutputEncoding = $utf8

  $stdinText = ''
  if ([Console]::IsInputRedirected) {
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), $utf8)
    $stdinText = $reader.ReadToEnd()
  }

  $bash = Find-GitBash
  if (-not $bash) {
    $msg = "bash do Git for Windows nao encontrado; hook '$Script' ignorado (fail-open). Instale Git for Windows ou defina a variavel HOOK_BASH."
    [Console]::Error.WriteLine("[run-hook] $msg")
    Write-DiagnosticLog "SCRIPT=$Script EVENT=bash-not-found"
    exit 0
  }

  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $bash
  $psi.Arguments = '"' + ($Script -replace '\\', '/') + '"'
  $psi.WorkingDirectory = (Get-Location).Path
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = $utf8
  $psi.StandardErrorEncoding = $utf8
  # MSYSTEM/CHERE_INVOKING: faz o bash herdar o cwd atual em vez de cair no
  # HOME do usuario (comportamento padrao de login shell do Git Bash).
  $psi.EnvironmentVariables['MSYSTEM'] = 'MINGW64'
  $psi.EnvironmentVariables['CHERE_INVOKING'] = '1'

  $proc = [System.Diagnostics.Process]::Start($psi)
  $outTask = $proc.StandardOutput.ReadToEndAsync()
  $errTask = $proc.StandardError.ReadToEndAsync()

  $stdinBytes = $utf8.GetBytes($stdinText)
  $proc.StandardInput.BaseStream.Write($stdinBytes, 0, $stdinBytes.Length)
  $proc.StandardInput.Close()

  if (-not $proc.WaitForExit($MaxSeconds * 1000)) {
    try { $proc.Kill() } catch { }
    $msg = "hook '$Script' excedeu ${MaxSeconds}s e foi encerrado (fail-open)."
    [Console]::Error.WriteLine("[run-hook] $msg")
    Write-DiagnosticLog "SCRIPT=$Script EVENT=timeout MAX_SECONDS=$MaxSeconds"
    exit 0
  }
  $proc.WaitForExit()

  $out = $outTask.Result
  $err = $errTask.Result
  if ($out) { [Console]::Out.Write($out) }
  if ($err) { [Console]::Error.Write($err) }
  exit $proc.ExitCode
}
catch {
  $msg = "falha ao executar '$Script': $($_.Exception.Message)"
  [Console]::Error.WriteLine("[run-hook] $msg")
  Write-DiagnosticLog "SCRIPT=$Script EVENT=error MESSAGE=$($_.Exception.Message)"
  exit 0
}
