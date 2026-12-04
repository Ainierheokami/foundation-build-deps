[CmdletBinding()]
param(
  [Parameter(Mandatory)]
  [string]$Workspace
)

$ErrorActionPreference = 'Stop'
$workspacePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Workspace)
if (Test-Path -LiteralPath $workspacePath) {
  throw "Choose a new workspace. Path already exists at $workspacePath"
}
New-Item -ItemType Directory -Path $workspacePath | Out-Null

function Get-PinnedArchive {
  param([string]$Url, [string]$Name, [string]$Sha256)
  $zip = Join-Path $workspacePath "$Name.zip"
  Invoke-WebRequest -Uri $Url -OutFile $zip
  if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Sha256) {
    throw "SHA-256 verification failed for $Name"
  }
  $extracted = Join-Path $workspacePath $Name
  Expand-Archive -LiteralPath $zip -DestinationPath $extracted
  return $extracted
}

$protoc = Get-PinnedArchive `
  'https://github.com/protocolbuffers/protobuf/releases/download/v32.1/protoc-32.1-win64.zip' `
  'protoc' '69569cbc178cd5785ecb7d93569913110677eafeb4b8f82970c361fad4c7cd66'
$wintun = Get-PinnedArchive 'https://www.wintun.net/builds/wintun-0.14.1.zip' `
  'wintun-sdk' '07c256185d6ee3652e09fa55c0b673e2624b565e02c4b9091c79ca7d2f24ef51'
$wintunDll = Join-Path $wintun 'wintun/bin/amd64/wintun.dll'
if ((Get-AuthenticodeSignature -LiteralPath $wintunDll).Status -ne 'Valid') {
  throw 'The official x64 Wintun DLL did not pass Authenticode verification'
}

$source = Join-Path $workspacePath 'source'
$sourceTree = & (Join-Path $PSScriptRoot 'prepare-source.ps1') -Destination $source -Target windows-x64
$env:PROTOC = Join-Path $protoc 'bin/protoc.exe'
$env:CARGO_NET_GIT_FETCH_WITH_CLI = 'true'
$features = 'wireguard,websocket,smoltcp,tun,socks5,kcp,quic,magic-dns,zstd,upnp,icmp-proxy,management,endpoint-discovery,extended-services,tcp-hole-punch'
Push-Location -LiteralPath $source
try {
  & cargo +1.95.0 build --locked --release -p easytier --bin easytier-core `
    --target x86_64-pc-windows-msvc --no-default-features --features $features
  if ($LASTEXITCODE -ne 0) {
    throw "Building the strict core failed with exit code $LASTEXITCODE"
  }
} finally {
  Pop-Location
}

$core = Join-Path $source 'target/x86_64-pc-windows-msvc/release/easytier-core.exe'
$imports = & dumpbin /nologo /dependents $core
if ($LASTEXITCODE -ne 0 -or !$imports) {
  throw 'Could not check the strict core Windows imports'
}
if ($imports -match '(?i)\b(packet|wpcap|windivert)\.dll\b') {
  throw 'The strict core imports a packet-capture or WinDivert DLL'
}

$bundle = Join-Path $workspacePath 'windows-x64'
New-Item -ItemType Directory -Path $bundle | Out-Null
Copy-Item -LiteralPath $core, $wintunDll -Destination $bundle
Copy-Item -LiteralPath (Join-Path $wintun 'wintun/LICENSE.txt') -Destination (Join-Path $bundle 'Wintun-LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $source 'LICENSE') -Destination (Join-Path $bundle 'EasyTier-LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'GPL-3.0.txt') -Destination $bundle
$bundleFiles = (Get-ChildItem -LiteralPath $bundle -File).FullName
$bundleZip = Join-Path $workspacePath 'strict-easytier-windows-x64.zip'
Compress-Archive -LiteralPath $bundleFiles -DestinationPath $bundleZip
$sourceZip = Join-Path $workspacePath 'strict-easytier-windows-source.zip'
$archiveArgs = @(
  'archive', '--format=zip', '--prefix=easytier-strict/', "--output=$sourceZip",
  "--add-file=$PSCommandPath",
  "--add-file=$(Join-Path $PSScriptRoot 'prepare-source.ps1')",
  "--add-file=$(Join-Path $PSScriptRoot 'strict-data-v1.patch')",
  "--add-file=$(Join-Path $PSScriptRoot 'windows-x64.patch')",
  "--add-file=$(Join-Path $PSScriptRoot 'GPL-3.0.txt')",
  $sourceTree, '--', '.', ':(exclude)easytier/third_party'
)
& git -C $source @archiveArgs
if ($LASTEXITCODE -ne 0) {
  throw 'Could not archive the corresponding Windows source'
}
Get-FileHash -LiteralPath $core, $wintunDll, $bundleZip, $sourceZip -Algorithm SHA256
