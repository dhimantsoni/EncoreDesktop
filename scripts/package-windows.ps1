#
#  package-windows.ps1
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/25/26.
#
# Builds Encore optimized and packs it as dist\Encore-<version>-windows-x64.zip: unzip it anywhere
# and open Encore.exe. The Swift and Visual C++ runtimes, libmpv, yt-dlp and deno are inside, with
# everyone's licenses. `scripts\package-windows.ps1 -Version 0.3.0-beta.1`
# `-SkipCompile` packs the Encore.exe from the last release build.
param([Parameter(Mandatory)][string]$Version, [switch]$SkipCompile)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot
& "$PSScriptRoot\build-windows.ps1" -Release -SkipCompile:$SkipCompile
$bin = Join-Path $root '.build\out\Products\Release-windows-x86_64'
if (-not (Test-Path "$bin\Encore.exe")) { throw "No Encore.exe in $bin" }

$name = "Encore-$Version-windows-x64"
$dist = Join-Path $root 'dist'
$app = Join-Path $dist $name
if (Test-Path $app) { Remove-Item -Recurse -Force $app }
New-Item -ItemType Directory -Force "$app\licenses" | Out-Null

# MARK: The app

foreach ($file in 'Encore.exe', 'Encore.ico', 'libmpv-2.dll', 'vulkan-1.dll', 'swift-winui_CWinAppSDK.bundle', 'tools') {
    Copy-Item -Recurse "$bin\$file" $app
}
# The Swift runtime, which comes with the Visual C++ one. It's in PATH where Swift is installed.
$core = (Get-Command swiftCore.dll -All | Where-Object Source -match '\\Runtimes\\' | Select-Object -First 1).Source
if (-not $core) { throw 'No Swift runtime in PATH' }
Copy-Item "$(Split-Path -Parent $core)\*.dll" $app

# MARK: Licenses

Copy-Item "$root\LICENSE" "$app\LICENSE.txt"
Copy-Item "$root\data\windows\THIRD-PARTY.txt" "$app\licenses"
foreach ($package in 'swift-winui', 'swift-crypto', 'swift-asn1', 'YTMusicKit') {
    foreach ($file in Get-ChildItem "$root\.build\checkouts\$package" -File | Where-Object Name -match '^(LICENSE|NOTICE)') {
        Copy-Item $file.FullName "$app\licenses\$package-$($file.BaseName).txt"
    }
}
$ytdlp = Get-Content "$bin\tools\yt-dlp.version"
$deno = Get-Content "$bin\tools\deno.version"
$texts = @{
    'yt-dlp-LICENSE.txt'     = "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$ytdlp/LICENSE"
    'yt-dlp-THIRD-PARTY.txt' = "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$ytdlp/THIRD_PARTY_LICENSES.txt"
    'deno-LICENSE.txt'       = "https://raw.githubusercontent.com/denoland/deno/v$deno/LICENSE.md"
    'mpv-Copyright.txt'      = 'https://raw.githubusercontent.com/mpv-player/mpv/af4a2cd749/Copyright'
    'mpv-LICENSE.LGPL.txt'   = 'https://raw.githubusercontent.com/mpv-player/mpv/af4a2cd749/LICENSE.LGPL'
    'swift-LICENSE.txt'      = 'https://raw.githubusercontent.com/swiftlang/swift/main/LICENSE.txt'
}
foreach ($file in $texts.Keys) { Invoke-WebRequest -UseBasicParsing $texts[$file] -OutFile "$app\licenses\$file" }

# MARK: The zip

$zip = "$app.zip"
if (Test-Path $zip) { Remove-Item $zip }
& "$env:SystemRoot\System32\tar.exe" -a -cf $zip -C $dist $name
if ($LASTEXITCODE) { throw "Couldn't write $zip" }
Write-Host ('> {0} ({1:N0} MB)' -f $zip, ((Get-Item $zip).Length / 1MB))
Write-Host "> SHA-256 $((Get-FileHash $zip).Hash)"
