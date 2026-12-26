# Paczki dla Windows (x64) z gotowego wydania: zip bez instalacji i instalator.
#
#   powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1 KATALOG_WYJSCIOWY
#
# Najpierw `flutter build windows --release`. Wersje bierze z pubspec.yaml (bez numeru
# po "+"). Instalator powstaje, gdy jest Inno Setup (ISCC.exe w PATH albo zmienna ISCC).
# Do obu paczek trafiaja biblioteki Visual C++ z Visual Studio, zeby aplikacja dzialala
# na Windows bez pakietu "Visual C++ Redistributable".
param([Parameter(Mandatory = $true)][string]$Out)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Join-Path $root 'build\windows\x64\runner\Release'
if (-not (Test-Path "$release\flutchat.exe")) { throw "Brak $release\flutchat.exe: najpierw flutter build windows --release" }
if (Test-Path "$release\data\flutter_assets\kernel_blob.bin") { throw "$release to wersja debug" }
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path

$line = Select-String -Path "$root\pubspec.yaml" -Pattern '^version:\s*([0-9.]+)([^+\s]*)(?:\+(\d+))?' | Select-Object -First 1
$groups = $line.Matches[0].Groups
$version = $groups[1].Value + $groups[2].Value
$build = if ($groups[3].Success) { $groups[3].Value } else { '0' }
$fileVersion = $groups[1].Value + '.' + $build

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
  Sort-Object { [version]$_.Parent.Parent.Name } | Select-Object -Last 1
if (-not $crt) { throw 'Brak bibliotek Visual C++ (VC\Redist) w Visual Studio' }

$work = Join-Path ([IO.Path]::GetTempPath()) ('flutchat-' + [guid]::NewGuid())
try {
  $app = Join-Path $work "flutchat-$version"
  New-Item -ItemType Directory $app | Out-Null
  # zlib.dll z ANGLE (media_kit) nikt nie laduje, a wymaga debugowego vcruntime140d.dll.
  Copy-Item "$release\*" $app -Recurse -Exclude '*.pdb', '*.lib', '*.exp', 'zlib.dll'
  foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item (Join-Path $crt.FullName $dll) $app
  }
  Copy-Item "$root\LICENSE" "$app\LICENSE.txt"

  $zip = Join-Path $Out "flutchat-$version-windows-x64.zip"
  if (Test-Path $zip) { Remove-Item $zip }
  # tar z Windows: klasy .NET zapisuja w zipie odwrotne ukosniki, ktorych inne systemy nie znaja.
  & "$env:SystemRoot\System32\tar.exe" -a -c -f $zip -C $work (Split-Path -Leaf $app)
  if ($LASTEXITCODE -ne 0) { throw "tar: kod $LASTEXITCODE" }
  Write-Output $zip

  $iscc = if ($env:ISCC) { $env:ISCC } else { (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source }
  if ($iscc) {
    & $iscc /Qp "/DAppVersion=$version" "/DFileVersion=$fileVersion" "/DSource=$app" "/O$Out" "$root\windows\packaging\flutchat.iss"
    if ($LASTEXITCODE -ne 0) { throw "ISCC: kod $LASTEXITCODE" }
    Write-Output (Join-Path $Out "flutchat-$version-windows-x64-setup.exe")
  } else {
    Write-Output 'Bez instalatora: brak ISCC.exe (Inno Setup)'
  }
} finally {
  if (Test-Path $work) { Remove-Item $work -Recurse -Force }
}
