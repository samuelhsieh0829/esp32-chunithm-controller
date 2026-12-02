<#
.SYNOPSIS
    Builds a release zip: chuniio DLLs (32 + 64-bit), the firmware from an ESP-IDF build dir,
    and the install / flash scripts from package\.

.DESCRIPTION
    Build the firmware first:
        main (ESP32-S3):            idf.py build
        ESP32-classic-16k (ESP32):  idf.py -B build-esp32 build
    The chip is read from the IDF_TARGET set in CMakeLists.txt (esp32s3 if not set), and the build dir
    whose flasher_args.json matches it is used.

.EXAMPLE
    .\scripts\make_release.ps1 -Version v2.1
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Version,
    [string]$BuildDir = '',
    [string]$OutDir = 'dist',
    [string]$Gcc32 = 'C:\msys64\mingw32\bin\gcc.exe',
    [string]$Gcc64 = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not [System.IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path $root $OutDir }

# --- target chip and build dir ---------------------------------------------
$target = 'esp32s3'
$cmake = Get-Content -LiteralPath (Join-Path $root 'CMakeLists.txt') -Raw
if ($cmake -match '(?m)^\s*set\(IDF_TARGET\s+(\w+)\)') { $target = $Matches[1] }

if (-not $BuildDir) {
    foreach ($candidate in @('build-esp32', 'build')) {
        $argsFile = Join-Path $root "$candidate\flasher_args.json"
        if ((Test-Path -LiteralPath $argsFile) -and ((Get-Content -LiteralPath $argsFile -Raw | ConvertFrom-Json).extra_esptool_args.chip -eq $target)) {
            $BuildDir = $candidate
            break
        }
    }
    if (-not $BuildDir) { throw "No build dir with a $target firmware. Build the firmware first." }
}
if (-not [System.IO.Path]::IsPathRooted($BuildDir)) { $BuildDir = Join-Path $root $BuildDir }
$flasherArgsPath = Join-Path $BuildDir 'flasher_args.json'
$flasherArgs = Get-Content -LiteralPath $flasherArgsPath -Raw | ConvertFrom-Json
if ($flasherArgs.extra_esptool_args.chip -ne $target) {
    throw "$BuildDir was built for $($flasherArgs.extra_esptool_args.chip), but CMakeLists.txt targets $target."
}

$variant = @{
    esp32s3 = @{ en = 'ESP32-S3 (main branch)'; zh = 'ESP32-S3（main branch）' }
    esp32   = @{ en = 'original ESP32 (ESP32-WROOM-32 / DevKitC, ESP32-classic-16k branch)'; zh = '原版 ESP32（ESP32-WROOM-32 / DevKitC，ESP32-classic-16k branch）' }
}[$target]
if (-not $variant) { throw "Unknown target $target" }

# --- staging dir ---------------------------------------------------------------
$name = "chunithm-controller-$Version-$target"
$stage = Join-Path $OutDir $name
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
foreach ($dir in @('chuniio', 'firmware', 'tools')) { New-Item -ItemType Directory -Path (Join-Path $stage $dir) -Force | Out-Null }

# --- chuniio DLLs ----------------------------------------------------------------
if (-not $Gcc64) {
    foreach ($candidate in @('C:\msys64\mingw64\bin\gcc.exe', 'C:\msys64\ucrt64\bin\gcc.exe')) {
        if (Test-Path -LiteralPath $candidate) { $Gcc64 = $candidate; break }
    }
}
if (-not (Test-Path -LiteralPath $Gcc32)) { throw "32-bit gcc not found: $Gcc32 (install mingw-w64-i686-gcc in MSYS2)" }
if (-not $Gcc64 -or -not (Test-Path -LiteralPath $Gcc64)) { throw '64-bit gcc not found (install mingw-w64-ucrt-x86_64-gcc in MSYS2)' }

function Get-PeMachine([string]$path) {
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $pe = [BitConverter]::ToInt32($bytes, 0x3C)
    return [BitConverter]::ToUInt16($bytes, $pe + 4)
}

function Build-Dll([string]$gcc, [string]$out, [int]$expectedMachine) {
    $oldPath = $env:PATH
    $env:PATH = (Split-Path -Parent $gcc) + ';' + $oldPath
    try {
        & $gcc -shared -O2 -s -Wall -Wextra -std=c11 -static-libgcc -o $out (Join-Path $root 'chuniio\chuniio.c')
        if ($LASTEXITCODE -ne 0) { throw "gcc failed: $gcc" }
    } finally {
        $env:PATH = $oldPath
    }
    if ((Get-PeMachine $out) -ne $expectedMachine) { throw "$out has the wrong architecture" }
}

Build-Dll $Gcc32 (Join-Path $stage 'chuniio\chuniio_x86.dll') 0x014C
Build-Dll $Gcc64 (Join-Path $stage 'chuniio\chuniio_x64.dll') 0x8664

# --- firmware ------------------------------------------------------------------
foreach ($entry in $flasherArgs.flash_files.PSObject.Properties) {
    Copy-Item -LiteralPath (Join-Path $BuildDir $entry.Value) -Destination (Join-Path $stage 'firmware')
}
Copy-Item -LiteralPath $flasherArgsPath -Destination (Join-Path $stage 'firmware\flash_args.json')

# --- scripts (Windows line endings; .ps1 / .txt get a UTF-8 BOM so Windows PowerShell 5.1 and Notepad read the Chinese text) ---
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$ascii = New-Object System.Text.UTF8Encoding($false)
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'package') -File) {
    $text = [System.IO.File]::ReadAllText($file.FullName) -replace "`r?`n", "`r`n"
    $text = $text.Replace('{VARIANT}', $variant.en).Replace('{VARIANT_EN}', $variant.en).Replace('{VARIANT_ZH}', $variant.zh)
    $encoding = $ascii
    if ($file.Extension -in @('.ps1', '.txt')) { $encoding = $utf8Bom }
    [System.IO.File]::WriteAllText((Join-Path $stage $file.Name), $text, $encoding)
}
Copy-Item -LiteralPath (Join-Path $root 'scripts\sensor_monitor.py') -Destination (Join-Path $stage 'tools')

# --- zip -------------------------------------------------------------------------
$zip = Join-Path $OutDir "$name.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
# Build the zip by hand so entry names use '/' (Windows PowerShell 5.1 would write '\', which other unzippers mishandle)
$archive = [System.IO.Compression.ZipFile]::Open($zip, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in Get-ChildItem -LiteralPath $stage -Recurse -File) {
        $entryName = $name + '/' + $file.FullName.Substring($stage.Length + 1).Replace('\', '/')
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $entryName, [System.IO.Compression.CompressionLevel]::Optimal)
    }
} finally {
    $archive.Dispose()
}
Write-Host "Created $zip"
