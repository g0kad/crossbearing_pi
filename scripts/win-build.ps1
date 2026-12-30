# Local Windows build without buildwin\win_deps.bat, which needs Chocolatey
# and admin rights and changes the user PATH permanently.
#
# Needs Visual Studio 2022 (Build Tools are enough) with the C++ workload.
# wxWidgets and portable gettext are downloaded once into cache\
# (git-ignored); environment changes last only for this script.
#
# Usage, from the repository root:
#   powershell -File scripts\win-build.ps1                 (Win32, wx 3.2.6)
#   powershell -File scripts\win-build.ps1 -Platform x64   (x64, wx 3.4.0)
# Output: build-win\CrossBearing-*_msvc-wx32-10-x86.tar.gz or
# build-win-x64\CrossBearing-*_msvc-64-10-x86_64.tar.gz, which can be
# installed with OpenCPN's Options > Plugins > Import plugin...
#
# The wxWidgets versions must match the ones OpenCPN itself is built with,
# as in buildwin\win_deps.bat.

param(
  [ValidateSet("Win32", "x64")]
  [string]$Platform = "Win32"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$cache = Join-Path $root "cache"
$gettext = Join-Path $cache "gettext"
New-Item -ItemType Directory -Force (Join-Path $cache "dl") | Out-Null

if ($Platform -eq "x64") {
  $wxVersion = "3.4.0"
  $wx = Join-Path $cache "wxWidgets-3.4-x64"
  $wxArch = "_x64"
  $wxLib = Join-Path $wx "lib\vc14x_x64_dll"
  $target = "msvc-64;10;x86_64"
  $build = "build-win-x64"
} else {
  $wxVersion = "3.2.6"
  $wx = Join-Path $cache "wxWidgets"
  $wxArch = ""
  $wxLib = Join-Path $wx "lib\vc_dll"
  $target = "msvc-wx32;10;x86"
  $build = "build-win"
}

if (-not (Test-Path $wxLib)) {
  $base = "https://github.com/wxWidgets/wxWidgets/releases/download/v$wxVersion"
  New-Item -ItemType Directory -Force $wx | Out-Null
  foreach ($f in "wxWidgets-$wxVersion-headers.7z", "wxMSW-${wxVersion}_vc14x${wxArch}_ReleaseDLL.7z", "wxMSW-${wxVersion}_vc14x${wxArch}_Dev.7z") {
    $dest = Join-Path $cache "dl\$f"
    Invoke-WebRequest "$base/$f" -OutFile $dest
    & "$env:SystemRoot\System32\tar.exe" -xf $dest -C $wx
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
  if ($Platform -eq "Win32") { Rename-Item (Join-Path $wx "lib\vc14x_dll") "vc_dll" }
}

if (-not (Test-Path (Join-Path $gettext "bin\msgfmt.exe"))) {
  $zip = Join-Path $cache "dl\gettext.zip"
  Invoke-WebRequest "https://github.com/mlocati/gettext-iconv-windows/releases/download/v1.0-v1.19/gettext1.0-iconv1.19-static-64.zip" -OutFile $zip
  Expand-Archive $zip -DestinationPath $gettext -Force
}

# Use Visual Studio's own CMake: the template's nested build calls "cmake"
# by name, and other CMakes on PATH may be too new.
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$cmakebin = Join-Path $vs "Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin"
$env:PATH = "$cmakebin;$gettext\bin;$wxLib;$env:PATH"
$env:WXWIN = $wx
$env:wxWidgets_ROOT_DIR = $wx
$env:wxWidgets_LIB_DIR = $wxLib

if (Test-Path $build) { Remove-Item -Recurse -Force $build }
cmake -S . -B $build -G "Visual Studio 17 2022" -A $Platform -DCMAKE_BUILD_TYPE=RelWithDebInfo `
  "-DwxWidgets_ROOT_DIR=$wx" "-DwxWidgets_LIB_DIR=$wxLib" "-DOCPN_TARGET_TUPLE=$target"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
cmake --build $build --target tarball --config RelWithDebInfo
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Get-ChildItem "$build\*.tar.gz" | ForEach-Object { "Built: $($_.FullName)" }
