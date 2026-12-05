[CmdletBinding()]
param(
  [Parameter(Mandatory)]
  [string]$Destination,

  [Parameter(Mandatory)]
  [ValidateSet('windows-x64', 'android-arm64')]
  [string]$Target
)

$ErrorActionPreference = 'Stop'
$upstream = 'https://github.com/EasyTier/EasyTier.git'
$revision = '0e5b90b1033237cb314c68d2a1424338e909af06'
$upstreamTree = '73d252e798ef26f33373b71c0fd175bab138a11d'
$strictTree = '0379e3bb8d3eb6ddf272598af72b93aacd0bc5e9'
$source = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if (Test-Path -LiteralPath $source) {
  throw "Choose a new source directory. Path already exists at $source"
}

function Invoke-Git {
  & git -C $source @args
  if ($LASTEXITCODE -ne 0) {
    throw "git failed with exit code $LASTEXITCODE"
  }
}

New-Item -ItemType Directory -Path $source | Out-Null
Invoke-Git init --quiet
Invoke-Git config core.autocrlf false
Invoke-Git fetch --no-tags --depth=1 $upstream $revision
Invoke-Git checkout --quiet --detach FETCH_HEAD
if ((Invoke-Git rev-parse HEAD) -ne $revision -or (Invoke-Git rev-parse 'HEAD^{tree}') -ne $upstreamTree) {
  throw 'EasyTier upstream commit or tree does not match the pin'
}

$commonPatch = Join-Path $PSScriptRoot 'strict-data-v1.patch'
Invoke-Git apply --index $commonPatch
if ((Invoke-Git write-tree) -ne $strictTree) {
  throw 'Patched strict-data v1 tree does not match the expected source'
}

Invoke-Git apply --index (Join-Path $PSScriptRoot 'udp-probe-scheduling.patch')
Invoke-Git apply --index (Join-Path $PSScriptRoot 'udp-stun-candidates.patch')
Invoke-Git apply --index (Join-Path $PSScriptRoot 'udp-nat-classification.patch')
Invoke-Git apply --index (Join-Path $PSScriptRoot "$Target.patch")
Invoke-Git diff --cached --check
Invoke-Git write-tree
