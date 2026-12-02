<#
.SYNOPSIS
    把 firmware 資料夾裡的韌體燒進 ESP32。
    Flashes the firmware in the firmware folder onto the ESP32.

.DESCRIPTION
    需要 Python。沒有 esptool 的話會問你要不要用 pip 安裝。
    燒錄位址和晶片型號從 firmware\flash_args.json 讀，所以 S3 版和原版 ESP32 版的包都用同一份腳本。
    Needs Python. Offers to pip install esptool if it's missing.

.EXAMPLE
    .\flash-firmware.ps1
    .\flash-firmware.ps1 -ComPort 5
#>
[CmdletBinding()]
param(
    [int]$ComPort = 0,
    [int]$Baud = 460800
)

$ErrorActionPreference = 'Stop'

function Write-Info([string]$zh, [string]$en) {
    Write-Host $zh
    if ($en) { Write-Host "  $en" -ForegroundColor DarkGray }
}

function Stop-WithError([string]$zh, [string]$en) {
    Write-Host ''
    Write-Host "錯誤：$zh" -ForegroundColor Red
    Write-Host "Error: $en" -ForegroundColor Red
    exit 1
}

$firmwareDir = Join-Path $PSScriptRoot 'firmware'
$argsPath = Join-Path $firmwareDir 'flash_args.json'
if (-not (Test-Path -LiteralPath $argsPath)) {
    Stop-WithError "找不到 $argsPath，請把整個 release 包解壓縮後再執行。" "Missing $argsPath. Extract the whole release package first."
}
$flashArgs = Get-Content -LiteralPath $argsPath -Raw | ConvertFrom-Json
$chip = $flashArgs.extra_esptool_args.chip

# ---------------------------------------------------------------------------
# Python + esptool
# ---------------------------------------------------------------------------

$python = $null
foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
    $exe = $candidate[0]
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { continue }
    $pre = @($candidate | Select-Object -Skip 1)
    & $exe @pre --version *> $null
    if ($LASTEXITCODE -eq 0) { $python = $candidate; break }
}
if (-not $python) {
    Stop-WithError '找不到 Python，請先到 https://www.python.org/downloads/ 安裝（安裝時勾選 Add python.exe to PATH）。' `
        'Python not found. Install it from https://www.python.org/downloads/ (tick "Add python.exe to PATH").'
}
$pyExe = $python[0]
$pyPre = @($python | Select-Object -Skip 1)

& $pyExe @pyPre -m esptool version *> $null
if ($LASTEXITCODE -ne 0) {
    $answer = Read-Host '還沒安裝 esptool，要現在用 pip 安裝嗎？(Y/n) / esptool is not installed. Install it with pip now? (Y/n)'
    if ($answer.Trim() -match '^(n|no)$') { Stop-WithError '沒有 esptool 沒辦法燒錄。' 'Can''t flash without esptool.' }
    & $pyExe @pyPre -m pip install esptool
    if ($LASTEXITCODE -ne 0) { Stop-WithError '安裝 esptool 失敗。' 'Failed to install esptool.' }
}

# ---------------------------------------------------------------------------
# COM 埠
# ---------------------------------------------------------------------------

function Get-SerialPorts {
    $ports = @()
    try {
        $ports = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "Name LIKE '%(COM%'" -ErrorAction Stop |
            ForEach-Object {
                if ($_.Name -match '\(COM(\d+)\)') { [pscustomobject]@{ Port = [int]$Matches[1]; Name = $_.Name } }
            })
    } catch { }
    if ($ports.Count -eq 0) {
        $ports = @([System.IO.Ports.SerialPort]::GetPortNames() | ForEach-Object {
                if ($_ -match '^COM(\d+)$') { [pscustomobject]@{ Port = [int]$Matches[1]; Name = $_ } }
            })
    }
    return @($ports | Sort-Object -Property Port -Unique)
}

if ($ComPort -le 0) {
    $ports = Get-SerialPorts
    $likely = @($ports | Where-Object { $_.Name -match 'CH34|CH910|CP210|Silicon Labs|USB-SERIAL|USB Serial|USB-Enhanced|JTAG|FTDI|UART' })
    $default = 0
    if ($likely.Count -eq 1) { $default = $likely[0].Port }
    elseif ($ports.Count -eq 1) { $default = $ports[0].Port }

    if ($ports.Count -gt 0) {
        Write-Info '目前電腦上的 COM 埠：' 'COM ports on this PC:'
        foreach ($p in $ports) { Write-Host "  COM$($p.Port)  $($p.Name)" }
    } else {
        Write-Info '找不到任何 COM 埠，請確認 ESP32 有用 USB 線接上電腦。' 'No COM ports found. Is the ESP32 plugged in?'
    }

    while ($true) {
        if ($default -gt 0) {
            $answer = Read-Host "輸入 ESP32 的 COM 號碼，直接按 Enter 用 COM$default / ESP32 COM number (Enter = COM$default)"
        } else {
            $answer = Read-Host 'ESP32 的 COM 號碼（例如 5） / ESP32 COM number (e.g. 5)'
        }
        $answer = $answer.Trim() -replace '^(?i)com', ''
        if ($answer -eq '' -and $default -gt 0) { $ComPort = $default; break }
        if ($answer -match '^\d+$' -and [int]$answer -gt 0) { $ComPort = [int]$answer; break }
    }
}

# ---------------------------------------------------------------------------
# 燒錄
# ---------------------------------------------------------------------------

$esptoolArgs = @('-m', 'esptool', '--chip', $chip, '-p', "COM$ComPort", '-b', "$Baud",
    '--before', $flashArgs.extra_esptool_args.before, '--after', $flashArgs.extra_esptool_args.after,
    'write_flash') + @($flashArgs.write_flash_args)

# esptool v5 把指令和選項改成用 - （write-flash、--flash-mode、default-reset），v4 用 _
$esptoolVersion = (& $pyExe @pyPre -m esptool version 2>$null | Out-String)
if ($esptoolVersion -match 'v(\d+)\.' -and [int]$Matches[1] -ge 5) {
    $esptoolArgs = @($esptoolArgs | ForEach-Object {
            if ($_ -like '--*' -or $_ -in @('write_flash', 'default_reset', 'hard_reset', 'no_reset', 'soft_reset')) { $_.Replace('_', '-') } else { $_ }
        })
}

foreach ($entry in ($flashArgs.flash_files.PSObject.Properties | Sort-Object { [Convert]::ToInt32($_.Name, 16) })) {
    $file = Join-Path $firmwareDir (Split-Path -Leaf $entry.Value)
    if (-not (Test-Path -LiteralPath $file)) { Stop-WithError "找不到 $file" "Missing $file" }
    $esptoolArgs += @($entry.Name, $file)
}

Write-Host ''
Write-Info "開始燒錄到 COM$ComPort（晶片：$chip）……" "Flashing to COM$ComPort (chip: $chip)..."
Write-Host ("  python " + ($esptoolArgs -join ' ')) -ForegroundColor DarkGray
& $pyExe @pyPre @esptoolArgs
if ($LASTEXITCODE -ne 0) {
    Stop-WithError '燒錄失敗。請確認 COM 號碼正確、沒有其他程式（例如遊戲或 sensor_monitor）開著這個 COM 埠；有些板子要按住 BOOT 鍵再開始燒錄。' `
        'Flashing failed. Check the COM number and that nothing else (the game, sensor_monitor) has the port open; some boards need BOOT held while flashing starts.'
}
Write-Host ''
Write-Host '燒錄完成！ / Flashed!' -ForegroundColor Green
