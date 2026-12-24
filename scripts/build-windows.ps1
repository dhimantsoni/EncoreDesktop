#
#  build-windows.ps1
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/25/26.
#
# Builds Encore for Windows and puts what it runs with beside it: libmpv, yt-dlp and deno.
#
#   scripts\build-windows.ps1                 debug build
#   scripts\build-windows.ps1 -Release        optimized build
#   scripts\build-windows.ps1 -Run            build, then open Encore
#   scripts\build-windows.ps1 -Product encore-check
#
# Needs Swift 6 and the Visual Studio C++ tools with a Windows SDK (see README). Downloads are
# pinned, checked against the checksums their releases publish, and kept in .build\vendor.
param(
    [switch]$Release,
    [switch]$Run,
    # Use the Encore.exe built before, and only refresh what's beside it.
    [switch]$SkipCompile,
    [string]$Product = 'Encore'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'  # Invoke-WebRequest is many times slower with its bar.
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot
$vendor = Join-Path $root '.build\vendor'
New-Item -ItemType Directory -Force $vendor | Out-Null

# yt-dlp's and deno's versions are pinned once, in fetch-tools.sh, for both platforms.
$pins = Get-Content (Join-Path $PSScriptRoot 'fetch-tools.sh') -Raw
function Get-Pin([string]$name) {
    if ($pins -notmatch "$name=`"\`$\{${name}:-([^}]+)\}`"") { throw "No $name in fetch-tools.sh" }
    $Matches[1]
}
$ytdlpVersion = Get-Pin 'YTDLP_VERSION'
$denoVersion = Get-Pin 'DENO_VERSION'

# libmpv, the LGPL build.
$mpvRelease = '2026-12-24-af4a2cd749'
$mpvAsset = 'mpv-dev-lgpl-x86_64-20261224-git-af4a2cd749.7z'
$mpvHash = '5ab4db003d5f4b36f51c73ca6260df5b7f84de719239f05c30d5dd7b860dd51a'

function Get-Vendored([string]$file, [string]$url) {
    $path = Join-Path $vendor $file
    if (-not (Test-Path $path)) {
        Write-Host "> downloading $file"
        Invoke-WebRequest -UseBasicParsing $url -OutFile "$path.part"
        Move-Item -Force "$path.part" $path
    }
    $path
}
function Assert-Hash([string]$path, [string]$expected) {
    $actual = (Get-FileHash -Algorithm SHA256 $path).Hash
    if (-not $expected -or $actual -ne $expected) {
        Remove-Item $path
        throw "$path doesn't match its published checksum; deleted it."
    }
}
function Find-Hash([string]$path) {
    if ((Get-Content $path -Raw) -match '\b[0-9A-Fa-f]{64}\b') { $Matches[0] }
}

# MARK: Downloads

$mpvArchive = Get-Vendored $mpvAsset "https://github.com/zhongfly/mpv-winbuild/releases/download/$mpvRelease/$mpvAsset"
Assert-Hash $mpvArchive $mpvHash
$mpv = Join-Path $vendor "mpv-$mpvRelease"
if (-not (Test-Path "$mpv\lib\mpv.lib")) {
    New-Item -ItemType Directory -Force "$mpv\lib" | Out-Null
    & "$env:SystemRoot\System32\tar.exe" -xf $mpvArchive -C $mpv
    if ($LASTEXITCODE) { throw "Couldn't unpack $mpvAsset" }
    # The module map links "mpv", so the linker looks for mpv.lib.
    Copy-Item "$mpv\libmpv.dll.a" "$mpv\lib\mpv.lib"
}

$ytdlpURL = "https://github.com/yt-dlp/yt-dlp/releases/download/$ytdlpVersion"
# The unpacked build: the single yt-dlp.exe spends seconds unpacking itself for every song.
$ytdlp = Get-Vendored "yt-dlp-$ytdlpVersion-win.zip" "$ytdlpURL/yt-dlp_win.zip"
$sums = Get-Vendored "yt-dlp-$ytdlpVersion.sums" "$ytdlpURL/SHA2-256SUMS"
$line = Get-Content $sums | Where-Object { $_ -match '\syt-dlp_win\.zip$' } | Select-Object -First 1
Assert-Hash $ytdlp ($line -split '\s+')[0]

$denoAsset = 'deno-x86_64-pc-windows-msvc.zip'
$denoURL = "https://github.com/denoland/deno/releases/download/v$denoVersion/$denoAsset"
$denoZip = Get-Vendored "deno-$denoVersion-x86_64-pc-windows-msvc.zip" $denoURL
$denoSum = Get-Vendored "deno-$denoVersion-x86_64-pc-windows-msvc.zip.sha256sum" "$denoURL.sha256sum"
Assert-Hash $denoZip (Find-Hash $denoSum)

# MARK: Build

$configuration = if ($Release) { 'release' } else { 'debug' }
$arguments = @('build', '--package-path', $root, '-c', $configuration, '--product', $Product,
               '-Xcc', "-I$mpv\include", '-Xlinker', "/LIBPATH:$mpv\lib")
# A windowed app: no console window behind it. Not in Package.swift, where it would reach the tests.
if ($Product -eq 'Encore') {
    $arguments += @('-Xlinker', '/SUBSYSTEM:WINDOWS', '-Xlinker', '/ENTRY:mainCRTStartup')
    # Its icon, for Explorer, shortcuts and the taskbar.
    $rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\rc.exe" |
        Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
    if (-not $rc) { throw 'No rc.exe: install a Windows SDK.' }
    $resources = Join-Path $root '.build\Encore.res'
    & $rc.FullName /nologo /fo $resources "$root\data\windows\Encore.rc"
    if ($LASTEXITCODE) { throw "rc.exe failed ($LASTEXITCODE)" }
    $arguments += @('-Xlinker', $resources)
}
if (-not $SkipCompile) {
    & swift @arguments
    if ($LASTEXITCODE) { throw "swift build failed ($LASTEXITCODE)" }
}
$bin = & swift @arguments --show-bin-path
if ($LASTEXITCODE) { throw 'swift build --show-bin-path failed' }

# MARK: What Encore runs with

$tools = Join-Path $bin 'tools'
New-Item -ItemType Directory -Force $tools | Out-Null
function Copy-IfNewer([string]$from, [string]$to) {
    if (-not (Test-Path $to) -or (Get-Item $to).Length -ne (Get-Item $from).Length) { Copy-Item -Force $from $to }
}
Copy-IfNewer "$mpv\libmpv-2.dll" "$bin\libmpv-2.dll"
# libmpv won't load without a vulkan-1.dll, which not every PC has (see vulkan-1.c).
& clang -shared -O2 -nostdlib -Xlinker /NOENTRY -Xlinker /NOIMPLIB -o "$bin\vulkan-1.dll" "$root\data\windows\vulkan-1.c"
if ($LASTEXITCODE) { throw "Couldn't build vulkan-1.dll" }
if ($Product -eq 'Encore') { Copy-Item -Force "$root\data\windows\Encore.ico" "$bin\Encore.ico" }
if (-not (Test-Path "$tools\yt-dlp\yt-dlp.exe") -or (Get-Content "$tools\yt-dlp.version" -ErrorAction SilentlyContinue) -ne $ytdlpVersion) {
    foreach ($old in "$tools\yt-dlp", "$tools\yt-dlp.exe") { if (Test-Path $old) { Remove-Item -Recurse -Force $old } }
    New-Item -ItemType Directory -Force "$tools\yt-dlp" | Out-Null
    & "$env:SystemRoot\System32\tar.exe" -xf $ytdlp -C "$tools\yt-dlp"
    if ($LASTEXITCODE) { throw "Couldn't unpack yt-dlp" }
}
if (-not (Test-Path "$tools\deno.exe") -or (Get-Content "$tools\deno.version" -ErrorAction SilentlyContinue) -ne $denoVersion) {
    Expand-Archive -Force $denoZip $tools
}
[IO.File]::WriteAllText("$tools\yt-dlp.version", $ytdlpVersion)
[IO.File]::WriteAllText("$tools\deno.version", $denoVersion)

Write-Host "> $bin\$Product.exe"
if ($Run) { Start-Process "$bin\$Product.exe" }
