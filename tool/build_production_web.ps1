[CmdletBinding()]
param(
  [string]$OutputDirectory = 'build/web',
  [switch]$NoPub
)

$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  if ((-not (Get-Command flutter -ErrorAction SilentlyContinue) -or
       -not (Get-Command dart -ErrorAction SilentlyContinue)) -and
      (Test-Path 'C:\tools\flutter\bin\flutter.bat')) {
    $env:PATH = 'C:\tools\flutter\bin;' + $env:PATH
  }
  & dart tool/verify_web_config.dart
  if ($LASTEXITCODE -ne 0) { throw 'Configuração web inválida.' }

  $output = [IO.Path]::GetFullPath((Join-Path (Get-Location) $OutputDirectory))
  $buildArgs = @(
    'build', 'web', '--release', '--base-href', '/oria/', '--output', $output,
    "--dart-define=SUPABASE_URL=$env:SUPABASE_URL",
    "--dart-define=SUPABASE_ANON_KEY=$env:SUPABASE_ANON_KEY"
  )
  if ($NoPub) { $buildArgs += '--no-pub' }
  & flutter @buildArgs
  if ($LASTEXITCODE -ne 0) { throw 'Build web falhou.' }

  & dart tool/verify_web_config.dart (Join-Path $output 'main.dart.js')
  if ($LASTEXITCODE -ne 0) { throw 'Build web reprovado. Publicação interrompida.' }
  & dart tool/version_web_entrypoints.dart $output
  if ($LASTEXITCODE -ne 0) { throw "Falha ao versionar os arquivos web." }
} finally {
  Pop-Location
}
