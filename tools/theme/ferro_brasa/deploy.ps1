# Copia para o cliente de jogo os arquivos que o tema mudou em relacao ao commit base.
# Antes de sobrescrever, guarda a versao que estava no cliente em <Dest>\_backup_tema_<data>\
# (cada arquivo so e guardado uma vez; para voltar, copie o conteudo dessa pasta por cima do cliente).
param(
  [string]$Dest = 'D:\Games\Apteris\otclient',
  [string]$BaseRef = '5af813f23'
)
$ErrorActionPreference = 'Stop'
$repo = (git -C $PSScriptRoot rev-parse --show-toplevel).Trim()
$files = @(git -C $repo diff --name-only $BaseRef -- data modules) + @(git -C $repo ls-files --others --exclude-standard -- data modules) |
  Where-Object { $_ } | Sort-Object -Unique
$backup = Join-Path $Dest ('_backup_tema_' + (Get-Date -Format 'yyyyMMdd'))
$first = -not (Test-Path $backup)
$n = 0
foreach ($f in $files) {
  $src = Join-Path $repo $f
  if (-not (Test-Path $src)) { continue }
  $dst = Join-Path $Dest $f
  $b = Join-Path $backup $f
  if ((Test-Path $dst) -and -not (Test-Path $b)) {
    New-Item -ItemType Directory -Force (Split-Path $b) | Out-Null
    Copy-Item $dst $b
  }
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
  Copy-Item $src $dst -Force
  $n++
}
"$n arquivos copiados para $Dest" + $(if ($first) { "; backup em $backup" } else { '' })
