ESP32 企鵝控制器 / ESP32 Penguin Controller — {VARIANT}
https://github.com/samuelhsieh0829/esp32-chunithm-controller

==============================================================
中文
==============================================================

這個包適用：{VARIANT_ZH}
接線請看 GitHub 上對應 branch 的 README。

1. 燒韌體（只要做一次）
   用 USB 線把 ESP32 接上電腦，雙擊 flash-firmware.bat，照提示輸入 COM 號碼。
   需要先安裝 Python（https://www.python.org/downloads/，安裝時勾選 Add python.exe to PATH），
   沒有 esptool 的話腳本會問你要不要自動安裝。

2. 套用到遊戲
   把遊戲的 bin 資料夾（裡面有 segatools.ini 的那個）拖到 install.bat 上，
   照提示選手台的 COM 號碼就好。
   - 也可以把整個資料夾放進 bin 裡再雙擊 install.bat，或直接雙擊後在視窗中選 bin 資料夾。
   - 會把 chuniio_x86.dll / chuniio_x64.dll 放進 bin\chuniio\，並設定 segatools.ini 的 [chuniio]。
   - 已經調過的觸控 / AIR 參數不會被蓋掉。
   - 改之前會自動備份成 segatools.ini.bak-日期時間。
   - 跑之前請先關掉遊戲。

3. 120fps（選用）
   用 install-120fps.bat 代替 install.bat（一樣把 bin 資料夾拖上去）。會設定：
   - [system] dipsw2=0（120fps 模式）、dipsw3=0（SP 機台；CVT 開 120fps 會在約 37 秒時自己關機）
   - [gfx] windowed=1、framed=0（無邊框視窗）
   - 有 DXVK 的話在 dxvk.conf 加上 d3d9.maxFrameRate = 120
   想改回 60fps 就用 install-60fps.bat。

4. 調整參數 / 檢查接線
   tools\sensor_monitor.py 可以不開遊戲直接看 16 個觸控值和 6 個 IR 的原始值：
     pip install pyserial
     python tools\sensor_monitor.py COM5 --reset
   拿 IR 的數值來調 segatools.ini 裡的 air1_threshold ~ air6_threshold。
   （它會佔用 COM 埠，遊戲開著的時候不能用。）

==============================================================
English
==============================================================

This package is for: {VARIANT_EN}
See the README on the matching GitHub branch for wiring.

1. Flash the firmware (once)
   Plug the ESP32 in over USB, double-click flash-firmware.bat and enter the COM number when asked.
   Needs Python (https://www.python.org/downloads/, tick "Add python.exe to PATH" when installing);
   the script offers to install esptool if it's missing.

2. Set up the game
   Drag the game's bin folder (the one with segatools.ini) onto install.bat and pick the controller's
   COM port when asked.
   - Or put this whole folder inside bin and double-click install.bat, or double-click it and pick
     the bin folder in the dialog.
   - Copies chuniio_x86.dll / chuniio_x64.dll into bin\chuniio\ and sets up [chuniio] in segatools.ini.
   - Touch / AIR values you already tuned are kept.
   - segatools.ini is backed up to segatools.ini.bak-<date-time> first.
   - Close the game before running it.

3. 120fps (optional)
   Use install-120fps.bat instead of install.bat (drag the bin folder onto it the same way). It sets:
   - [system] dipsw2=0 (120fps mode), dipsw3=0 (SP cabinet; with CVT, 120fps makes the game shut
     itself down after about 37 seconds)
   - [gfx] windowed=1, framed=0 (borderless window)
   - d3d9.maxFrameRate = 120 in dxvk.conf, if the game uses DXVK
   Use install-60fps.bat to go back to 60fps.

4. Tuning / checking the wiring
   tools\sensor_monitor.py shows the 16 touch values and 6 raw IR values without the game:
     pip install pyserial
     python tools\sensor_monitor.py COM5 --reset
   Use the IR values to tune air1_threshold ~ air6_threshold in segatools.ini.
   (It holds the COM port, so close the game first.)
