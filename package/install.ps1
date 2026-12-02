<#
.SYNOPSIS
    把手台需要的設定套用到 CHUNITHM 遊戲資料夾。
    Applies the controller setup to a CHUNITHM game folder.

.DESCRIPTION
    - 把 chuniio\chuniio_x86.dll / chuniio_x64.dll 複製到遊戲的 bin\chuniio\
    - 在 segatools.ini 的 [chuniio] 寫入 DLL 路徑、COM 埠，以及還沒設定過的預設參數
      （已經調過的觸控 / AIR 參數不會被蓋掉）
    - 加 -Fps 120 會順便開 120fps 模式；-Fps 60 會改回 60fps
    - 改之前會先備份 segatools.ini（和 dxvk.conf）

    用法（最簡單）：把遊戲的 bin 資料夾拖到 install.bat 上。
    Easiest: drag the game's bin folder onto install.bat.

.EXAMPLE
    .\install.ps1 "D:\CHUNITHM\bin"
    .\install.ps1 "D:\CHUNITHM\bin" -ComPort 5 -Fps 120
#>
[CmdletBinding()]
param(
    # 遊戲的 bin 資料夾、遊戲根目錄或 segatools.ini 的路徑。不給的話會自己找，找不到就跳出選擇視窗。
    [Parameter(Position = 0)]
    [string]$Target,

    # 手台的 COM 埠號碼（例如 5 代表 COM5）。不給的話會列出目前的 COM 埠讓你選。
    [int]$ComPort = 0,

    # 120 = 開 120fps 模式，60 = 改回 60fps。不給就不動。
    [ValidateSet('', '60', '120')]
    [string]$Fps = '',

    # 不要問任何問題（COM 埠沿用原本的設定或自動偵測的結果）
    [switch]$NoPrompt
)

$ErrorActionPreference = 'Stop'

function Write-Info([string]$zh, [string]$en) {
    Write-Host $zh
    if ($en) { Write-Host "  $en" -ForegroundColor DarkGray }
}

function Write-Warn([string]$zh, [string]$en) {
    Write-Host "注意：$zh" -ForegroundColor Yellow
    if ($en) { Write-Host "  Note: $en" -ForegroundColor DarkYellow }
}

function Stop-WithError([string]$zh, [string]$en) {
    Write-Host ''
    Write-Host "錯誤：$zh" -ForegroundColor Red
    Write-Host "Error: $en" -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
# 1. 找遊戲的 bin 資料夾
# ---------------------------------------------------------------------------

function Find-BinDir([string]$path) {
    if (-not $path) { return $null }
    $path = $path.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    if (Test-Path -LiteralPath $path -PathType Leaf) { $path = Split-Path -Parent $path }
    foreach ($candidate in @($path, (Join-Path $path 'bin'))) {
        if (Test-Path -LiteralPath (Join-Path $candidate 'segatools.ini') -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).ProviderPath
        }
    }
    return $null
}

$scriptDir = $PSScriptRoot
$bin = $null

if ($Target) {
    $bin = Find-BinDir $Target
    if (-not $bin) {
        Stop-WithError "在「$Target」裡找不到 segatools.ini，請拖遊戲的 bin 資料夾進來。" `
            "No segatools.ini found in '$Target'. Drag the game's bin folder onto install.bat."
    }
} else {
    # 腳本（或整個解壓縮出來的資料夾）被放進 bin 裡的情況
    foreach ($candidate in @($scriptDir, (Split-Path -Parent $scriptDir))) {
        $bin = Find-BinDir $candidate
        if ($bin) { break }
    }
}

if (-not $bin) {
    if ($NoPrompt) {
        Stop-WithError '找不到遊戲的 bin 資料夾，請指定路徑。' 'Could not find the game''s bin folder; pass its path.'
    }
    Write-Info '請在跳出的視窗中選擇遊戲的 bin 資料夾（裡面有 segatools.ini）……' `
        'Pick the game''s bin folder (the one with segatools.ini) in the dialog...'
    Add-Type -AssemblyName System.Windows.Forms
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = '選擇遊戲的 bin 資料夾（裡面有 segatools.ini） / Pick the game''s bin folder'
    $dialog.ShowNewFolderButton = $false
    $result = $dialog.ShowDialog($owner)
    $owner.Dispose()
    if ($result -ne [System.Windows.Forms.DialogResult]::OK) {
        Stop-WithError '已取消。' 'Cancelled.'
    }
    $bin = Find-BinDir $dialog.SelectedPath
    if (-not $bin) {
        Stop-WithError "在「$($dialog.SelectedPath)」裡找不到 segatools.ini。" "No segatools.ini found in '$($dialog.SelectedPath)'."
    }
}

Write-Info "遊戲資料夾：$bin" "Game folder: $bin"

# CHUNITHM NEW 以後是 chusanApp.exe（遊戲 32 位元 + amdaemon 64 位元）；更舊的版本是 chuniApp.exe（全部 32 位元）
$isChusan = Test-Path -LiteralPath (Join-Path $bin 'chusanApp.exe')
$isChuni = Test-Path -LiteralPath (Join-Path $bin 'chuniApp.exe')
if (-not $isChusan -and -not $isChuni) {
    Write-Warn '這個資料夾裡沒有 chusanApp.exe 或 chuniApp.exe，當成 CHUNITHM NEW 以後的版本處理。' `
        'No chusanApp.exe or chuniApp.exe here; assuming CHUNITHM NEW or later.'
    $isChusan = $true
}

$running = Get-Process -Name chusanApp, chuniApp, amdaemon -ErrorAction SilentlyContinue
if ($running) {
    Stop-WithError '遊戲還在執行，請先關掉遊戲再跑一次。' 'The game is still running. Close it and run this again.'
}

# ---------------------------------------------------------------------------
# 2. 複製 chuniio DLL
# ---------------------------------------------------------------------------

$dllSourceDir = Join-Path $scriptDir 'chuniio'
$dllNames = @('chuniio_x86.dll', 'chuniio_x64.dll')
foreach ($name in $dllNames) {
    if (-not (Test-Path -LiteralPath (Join-Path $dllSourceDir $name) -PathType Leaf)) {
        Stop-WithError "找不到 $dllSourceDir\$name。請把整個 release 包解壓縮後再執行，不要只拿出這個腳本。" `
            "Missing $dllSourceDir\$name. Extract the whole release package, not just this script."
    }
}

$dllTargetDir = Join-Path $bin 'chuniio'
New-Item -ItemType Directory -Path $dllTargetDir -Force | Out-Null
foreach ($name in $dllNames) {
    $source = Join-Path $dllSourceDir $name
    $destination = Join-Path $dllTargetDir $name
    if ((Resolve-Path -LiteralPath $source).ProviderPath -ne $destination) {
        try {
            Copy-Item -LiteralPath $source -Destination $destination -Force
        } catch {
            Stop-WithError "沒辦法寫入 $destination（遊戲是不是還開著？）" "Could not write $destination (is the game still running?)"
        }
    }
}
$dllX86 = Join-Path $dllTargetDir 'chuniio_x86.dll'
$dllX64 = Join-Path $dllTargetDir 'chuniio_x64.dll'
Write-Info "已複製 chuniio_x86.dll / chuniio_x64.dll 到 $dllTargetDir" "Copied the chuniio DLLs to $dllTargetDir"

# ---------------------------------------------------------------------------
# 3. 讀 segatools.ini（保留原本的編碼、換行和註解）
# ---------------------------------------------------------------------------

$iniPath = Join-Path $bin 'segatools.ini'
$iniBytes = [System.IO.File]::ReadAllBytes($iniPath)
$latin1 = [System.Text.Encoding]::GetEncoding(28591)
$ansi = [System.Text.Encoding]::Default

if ($iniBytes.Length -ge 2 -and $iniBytes[0] -eq 0xFF -and $iniBytes[1] -eq 0xFE) {
    $iniEncoding = 'utf16'
    $iniText = [System.Text.Encoding]::Unicode.GetString($iniBytes, 2, $iniBytes.Length - 2)
} elseif ($iniBytes.Length -ge 3 -and $iniBytes[0] -eq 0xEF -and $iniBytes[1] -eq 0xBB -and $iniBytes[2] -eq 0xBF) {
    $iniEncoding = 'utf8bom'
    $iniText = [System.Text.Encoding]::UTF8.GetString($iniBytes, 3, $iniBytes.Length - 3)
} else {
    # 沒有 BOM：Windows 用系統的 ANSI 編碼讀。這裡用 Latin-1 讀進來，原本的每個 byte 都會原封不動寫回去。
    $iniEncoding = 'ansi'
    $iniText = $latin1.GetString($iniBytes)
}

$newline = "`n"
if ($iniText.Contains("`r`n")) { $newline = "`r`n" }
$endsWithNewline = $iniText.EndsWith("`n")
$lines = New-Object System.Collections.Generic.List[string]
foreach ($line in ($iniText -split "`r?`n")) { $lines.Add($line) }
if ($endsWithNewline -and $lines.Count -gt 0) { $lines.RemoveAt($lines.Count - 1) }

# 把要寫進 ini 的值轉成跟檔案一樣的編碼
function ConvertTo-IniText([string]$value) {
    if ($iniEncoding -ne 'ansi') { return $value }
    $encoded = $ansi.GetBytes($value)
    if ($ansi.GetString($encoded) -ne $value) {
        Write-Warn "「$value」裡有目前系統編碼存不下的字，遊戲可能讀不到。建議把遊戲放在只有英文的路徑。" `
            "'$value' has characters the system code page can't store; the game may not read it. Use an English-only path."
    }
    return $latin1.GetString($encoded)
}

function ConvertFrom-IniText([string]$value) {
    if ($iniEncoding -ne 'ansi') { return $value }
    return $ansi.GetString($latin1.GetBytes($value))
}

function Find-IniSection([string]$section) {
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[\s*([^\]]+?)\s*\]' -and $Matches[1] -ieq $section) { return $i }
    }
    return -1
}

function Get-IniSectionEnd([int]$start) {
    for ($i = $start + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[') { return $i }
    }
    return $lines.Count
}

function Get-IniValue([string]$section, [string]$key) {
    $start = Find-IniSection $section
    if ($start -lt 0) { return $null }
    $end = Get-IniSectionEnd $start
    $pattern = '^\s*' + [regex]::Escape($key) + '\s*=(.*)$'
    for ($i = $start + 1; $i -lt $end; $i++) {
        if ($lines[$i] -match $pattern) {
            return (ConvertFrom-IniText (($Matches[1] -replace ';.*$', '').Trim()))
        }
    }
    return $null
}

$changes = New-Object System.Collections.Generic.List[string]

# 設定 [section] key=value。-IfMissing：已經有這個 key 就不動（保留使用者調過的值）
function Set-IniValue {
    param([string]$Section, [string]$Key, [string]$Value, [switch]$IfMissing)

    $newLine = "$Key=$(ConvertTo-IniText $Value)"
    $start = Find-IniSection $Section
    if ($start -lt 0) {
        while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
        if ($lines.Count -gt 0) { $lines.Add('') }
        $lines.Add("[$Section]")
        $lines.Add($newLine)
        $changes.Add("  [$Section] $Key=$Value")
        return
    }

    $end = Get-IniSectionEnd $start
    $pattern = '^\s*' + [regex]::Escape($Key) + '\s*='
    for ($i = $start + 1; $i -lt $end; $i++) {
        if ($lines[$i] -match $pattern) {
            if ($IfMissing -or $lines[$i] -ceq $newLine) { return }
            $lines[$i] = $newLine
            $changes.Add("  [$Section] $Key=$Value")
            return
        }
    }

    $insertAt = $end
    while ($insertAt -gt $start + 1 -and $lines[$insertAt - 1].Trim() -eq '') { $insertAt-- }
    $lines.Insert($insertAt, $newLine)
    $changes.Add("  [$Section] $Key=$Value")
}

# ---------------------------------------------------------------------------
# 4. COM 埠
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
    $existingPort = 0
    $existingText = Get-IniValue 'chuniio' 'com_port'
    if ($existingText -match '^\d+$') { $existingPort = [int]$existingText }

    $ports = Get-SerialPorts
    # ESP32 開發板常見的 USB 轉序列晶片
    $likely = @($ports | Where-Object { $_.Name -match 'CH34|CH910|CP210|Silicon Labs|USB-SERIAL|USB Serial|USB-Enhanced|JTAG|FTDI|UART' })

    $default = 0
    if ($likely.Count -eq 1) { $default = $likely[0].Port }
    elseif ($existingPort -gt 0) { $default = $existingPort }
    elseif ($ports.Count -eq 1) { $default = $ports[0].Port }

    Write-Host ''
    if ($ports.Count -gt 0) {
        Write-Info '目前電腦上的 COM 埠：' 'COM ports on this PC:'
        foreach ($p in $ports) { Write-Host "  COM$($p.Port)  $($p.Name)" }
    } else {
        Write-Warn '找不到任何 COM 埠，手台有插上嗎？' 'No COM ports found. Is the controller plugged in?'
    }
    if ($existingPort -gt 0) { Write-Info "segatools.ini 目前設定的是 COM$existingPort" "segatools.ini currently uses COM$existingPort" }

    if ($NoPrompt) {
        $ComPort = $default
    } else {
        while ($true) {
            if ($default -gt 0) {
                $answer = Read-Host "輸入手台的 COM 號碼，直接按 Enter 用 COM$default / Controller COM number (Enter = COM$default)"
            } else {
                $answer = Read-Host '輸入手台的 COM 號碼（例如 5），直接按 Enter 跳過 / Controller COM number (Enter = skip)'
            }
            $answer = $answer.Trim() -replace '^(?i)com', ''
            if ($answer -eq '') { $ComPort = $default; break }
            if ($answer -match '^\d+$' -and [int]$answer -gt 0) { $ComPort = [int]$answer; break }
            Write-Warn '請輸入數字，例如 5。' 'Enter a number, e.g. 5.'
        }
    }
}

# ---------------------------------------------------------------------------
# 5. 寫入 [chuniio] 設定
# ---------------------------------------------------------------------------

if ($isChusan) {
    # 32 位元給遊戲、64 位元給 amdaemon；path= 留空才不會走 chu2to3（開機會多等 2～4 分鐘）
    Set-IniValue 'chuniio' 'path' ''
    Set-IniValue 'chuniio' 'path32' $dllX86
    Set-IniValue 'chuniio' 'path64' $dllX64
} else {
    # 舊版 CHUNITHM 全部都是 32 位元
    Set-IniValue 'chuniio' 'path' $dllX86
}

if ($ComPort -gt 0) {
    Set-IniValue 'chuniio' 'com_port' "$ComPort"
} else {
    Write-Warn '沒有設定 COM 埠，之後要自己在 segatools.ini 的 [chuniio] 填 com_port。' `
        'No COM port set; fill in com_port under [chuniio] in segatools.ini yourself.'
}

# 下面這些只有在還沒設定過的時候才寫入，已經調過的值不會被蓋掉
$defaults = [ordered]@{
    baud_rate             = '2000000'
    auto_baud             = '1'
    debug_window          = '1'
    touch_deadzone        = '24'
    touch_on_threshold    = '200'
    touch_off_threshold   = '70'
    touch_scale           = '8'
    stale_timeout_ms      = '250'
    air_higher_is_blocked = '1'
    air_hysteresis        = '80'
    air1_threshold        = '3300'
    air2_threshold        = '3400'
    air3_threshold        = '3600'
    air4_threshold        = '3700'
    air5_threshold        = '4050'
    air6_threshold        = '4060'
}
foreach ($key in $defaults.Keys) {
    Set-IniValue 'chuniio' $key $defaults[$key] -IfMissing
}

Set-IniValue 'slider' 'enable' '1'

# ---------------------------------------------------------------------------
# 6. 120fps / 60fps
# ---------------------------------------------------------------------------

$dxvkPath = Join-Path $bin 'dxvk.conf'
$dxvkLines = $null

if ($Fps -ne '' -and -not $isChusan) {
    Write-Warn '120fps 設定只適用 CHUNITHM NEW 以後的版本，這次跳過。' '120fps only applies to CHUNITHM NEW and later; skipped.'
    $Fps = ''
}

if ($Fps -eq '120') {
    # dipsw2=0：120fps 模式。dipsw3=0：SP 機台。120fps 搭 CVT（dipsw3=1）時 amdaemon 會在 37 秒左右自己關掉。
    Set-IniValue 'system' 'enable' '1'
    Set-IniValue 'system' 'dipsw2' '0'
    Set-IniValue 'system' 'dipsw3' '0'
    # 無邊框視窗
    Set-IniValue 'gfx' 'windowed' '1'
    Set-IniValue 'gfx' 'framed' '0'

    $hasDxvk = (Test-Path -LiteralPath (Join-Path $bin 'dxvk.dll')) -or (Test-Path -LiteralPath (Join-Path $bin 'd3d9.dll')) -or (Test-Path -LiteralPath $dxvkPath)
    if ($hasDxvk) {
        $dxvkLines = New-Object System.Collections.Generic.List[string]
        if (Test-Path -LiteralPath $dxvkPath) {
            foreach ($line in [System.IO.File]::ReadAllLines($dxvkPath)) { $dxvkLines.Add($line) }
        }
        $found = $false
        for ($i = 0; $i -lt $dxvkLines.Count; $i++) {
            if ($dxvkLines[$i] -match '^\s*#?\s*d3d9\.maxFrameRate\s*=') {
                $dxvkLines[$i] = 'd3d9.maxFrameRate = 120'
                $found = $true
            }
        }
        if (-not $found) {
            $dxvkLines.Add('# CHUNITHM 120FPS mode: cap rendering at 120 fps')
            $dxvkLines.Add('d3d9.maxFrameRate = 120')
        }
    } else {
        Write-Warn '找不到 DXVK，沒辦法用 dxvk.conf 把畫面鎖在 120fps。如果畫面不穩，請用 120Hz 螢幕或顯示卡驅動的 FPS 上限鎖在 120。' `
            'DXVK not found, so dxvk.conf can''t cap the game at 120 fps. If it runs unevenly, use a 120Hz monitor or a driver FPS cap of 120.'
    }
} elseif ($Fps -eq '60') {
    Set-IniValue 'system' 'dipsw2' '1'
    if (Test-Path -LiteralPath $dxvkPath) {
        $dxvkLines = New-Object System.Collections.Generic.List[string]
        foreach ($line in [System.IO.File]::ReadAllLines($dxvkPath)) {
            if ($line -match '^\s*d3d9\.maxFrameRate\s*=') { $line = "# $line" }
            $dxvkLines.Add($line)
        }
    }
}

# ---------------------------------------------------------------------------
# 7. 備份並寫回
# ---------------------------------------------------------------------------

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

if ($changes.Count -gt 0) {
    $backup = "$iniPath.bak-$stamp"
    Copy-Item -LiteralPath $iniPath -Destination $backup
    $outText = [string]::Join($newline, $lines)
    if ($endsWithNewline) { $outText += $newline }
    switch ($iniEncoding) {
        'utf16' { $outBytes = [byte[]](0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes($outText) }
        'utf8bom' { $outBytes = [byte[]](0xEF, 0xBB, 0xBF) + [System.Text.Encoding]::UTF8.GetBytes($outText) }
        default { $outBytes = $latin1.GetBytes($outText) }
    }
    [System.IO.File]::WriteAllBytes($iniPath, $outBytes)

    Write-Host ''
    Write-Info 'segatools.ini 改了這些設定：' 'Changed in segatools.ini:'
    foreach ($change in $changes) { Write-Host $change -ForegroundColor Green }
    Write-Info "原本的檔案備份在 $backup" "Backup of the original: $backup"
} else {
    Write-Host ''
    Write-Info 'segatools.ini 已經是正確的設定，沒有改動。' 'segatools.ini was already set up; nothing changed.'
}

$dxvkOld = $null
if (Test-Path -LiteralPath $dxvkPath) { $dxvkOld = [string]::Join("`n", [System.IO.File]::ReadAllLines($dxvkPath)) }
if ($null -ne $dxvkLines -and $dxvkOld -ne [string]::Join("`n", $dxvkLines)) {
    if ($null -ne $dxvkOld) { Copy-Item -LiteralPath $dxvkPath -Destination "$dxvkPath.bak-$stamp" }
    [System.IO.File]::WriteAllLines($dxvkPath, $dxvkLines)
    if ($Fps -eq '120') {
        Write-Info '已在 dxvk.conf 設定 d3d9.maxFrameRate = 120' 'Set d3d9.maxFrameRate = 120 in dxvk.conf'
    } else {
        Write-Info '已關掉 dxvk.conf 裡的 120fps 上限' 'Disabled the 120 fps cap in dxvk.conf'
    }
}

Write-Host ''
if ($Fps -eq '120') {
    Write-Info '已開啟 120fps 模式（SP 機台設定 + 無邊框視窗）。' '120fps mode is on (SP cabinet setting + borderless window).'
} elseif ($Fps -eq '60') {
    Write-Info '已改回 60fps 模式。' 'Switched back to 60fps mode.'
}
Write-Host '完成！ / Done!' -ForegroundColor Green
