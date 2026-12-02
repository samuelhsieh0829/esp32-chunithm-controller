# ESP32 企鵝控制器
一款基於 ~~ESP32-S3~~ 原版 ESP32（非 S3）的16鍵中二手台 <br>
If you want to read English version [here](README.md)

> [!IMPORTANT]
> **這個 branch 是「原版 ESP32」（ESP32-WROOM-32 / DevKitC 這種，不是 S3）專用的版本**，ESP32-S3 版在 [`main`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/main)。chuniio 跟序列封包格式兩邊一樣，只有韌體腳位不同。
>
> 下面的原文是照 S3 寫的：腳位不一樣的地方我用刪除線標起來，換成原版 ESP32 的腳位。這次更新改了什麼寫在最底下的[更新日誌](#更新日誌)，原文中被這次更新影響到的地方也一樣用刪除線標起來，並補上新的說明。

## ESP32（非 S3）版接線

| 功能 | ESP32 腳位 |
|---|---|
| MPR121 SDA（兩顆共用） | GPIO21 |
| MPR121 SCL（兩顆共用） | GPIO22 |
| mpr121-1 位址 | ADD 接 GND（0x5A） |
| mpr121-2 位址 | ADD 接 SDA（0x5C） |
| IR 光電晶體 1（最下面） | GPIO13（ADC2_CH4） |
| IR 光電晶體 2 | GPIO12（ADC2_CH5） |
| IR 光電晶體 3 | GPIO14（ADC2_CH6） |
| IR 光電晶體 4 | GPIO27（ADC2_CH7） |
| IR 光電晶體 5 | GPIO26（ADC2_CH9） |
| IR 光電晶體 6（最上面） | GPIO25（ADC2_CH8） |

注意：
- GPIO12 是開機 strapping 腳，開機瞬間必須是低電位。照下面 1MΩ 上拉的電路是OK的，但**不要**換成更小的上拉電阻（例如 10k），不然可能開不了機。
- 序列埠一樣是 2000000 baud。如果板子上的 USB 轉 UART 晶片是舊的 **CP2102**（不是 CP2102N），它跑不到 2M，要換 CH340/CP2102N 的板子。

編譯 / 燒錄（target 已經在 `CMakeLists.txt` 固定成 esp32，用獨立的 build 資料夾跟 `sdkconfig.esp32`，不會蓋到 main 的 S3 設定；用 VSCode 插件的話 target 選 esp32，如果原本的 `build/` 是 S3 編過的要先 fullclean）：

```bash
idf.py -B build-esp32 build
idf.py -B build-esp32 -p COM5 flash
```

不開遊戲先測接線（需要 `pip install pyserial`）：

```bash
python scripts/sensor_monitor.py COM5 --reset
```

會即時顯示 16 個觸控值（左到右）跟 6 個 IR 原始 ADC 值（下到上），MPR121 初始化失敗也會顯示在下面。

# 軟體部分

首先，這整個專案的程式90%都是我**vibe coding**出來的(因為我根本不太會寫C qq，尤其是動態庫這我完全不懂，韌體只學過Arduino，esp-idf還太菜)，所以如果你覺得這是坨屎山，那不是我的問題，是 GPT-5.3-Codex·Xhigh跟Opus 5.5的錯 :D <br>

但至少在我這裡跑得動(我基本上只會commit能動的版本)，所以如果你不能用，就去問 AI 吧 :DDDDDD <br>

軟體可以分為兩個部分：ESP32韌體和chuniio。 ESP32負責讀取並輸出觸控面板和紅外線光電晶體的原始數值，而chuniio透過序列埠取得這些值，轉換成中二軟體看得懂的格式然後用一些我不懂但聽起來很屌的方式注入近遊戲裡面。對我就說我不會dll injection，但反正AI幫我弄好了，我負責在旁邊玩世界計畫等它跑就好了XD<br>

~~如果你相信我，可以直接下載[release包](artifacts\chunithm-release.zip)，就不用自己編譯了(當然那個包也是AI幫我生好的)~~

> **更新：** 上面那個 release 包裡的韌體是 S3 版，原版 ESP32 燒不進去；裡面的 chuniio.dll 也是這次更新之前的舊版。原版 ESP32 請到 GitHub Releases 下載 [`chunithm-controller-v2.1-esp32.zip`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32)，裡面有原版 ESP32 的韌體、32/64 位元的 chuniio，還有幾個雙擊就能用的腳本：
> - `flash-firmware.bat`：燒韌體（需要先裝 Python，沒有 esptool 的話它會問你要不要幫你裝）
> - `install.bat`：**把遊戲的 bin 資料夾拖到它上面**，就會把 chuniio 放好、把 segatools.ini 改好。改之前會先備份，已經調過的觸控 / AIR 參數不會被蓋掉。
> - `install-120fps.bat` / `install-60fps.bat`：跟 `install.bat` 一樣，再順便切到 120fps / 切回 60fps（120fps 會設定 SP 機台、無邊框視窗，有 DXVK 的話會在 dxvk.conf 鎖 120fps）
>
> 詳細說明在包裡的 `README.txt`。腳本的原始檔在 [`package/`](package)。想自己編譯的話，韌體照最上面的步驟，chuniio 照下面。

## ESP32 韌體

如果你用VSCode，安裝 esp-idf的插件，選擇開發板(~~我用ESP32-S3-JTAG……，就是帶USB-OTG的版本，但因為我沒用到HID，所以理論上任何ESP32都應該要能運作~~ 這個 branch 要選原版 ESP32，target 選 esp32)，以及COM口，將此資料夾作為Project打開，然後使用底部的按鈕進行build、flash就行啦🥳如果有啥不能運作，像是缺了什麼依賴、還是缺了有我的春天(?，那就去問AI吧，或這是問[samuelhsieh_ai](https://github.com/samuelhsieh0829/samuelhsieh)🗣️

如果您喜歡CLI，那AI說可以直接打esp-idf的指令：

```bash
idf.py set-target esp32s3

idf.py build
```

> **更新：** ~~`idf.py set-target esp32s3`~~ 這個 branch 不要跑這行。target 已經在 `CMakeLists.txt` 固定成 esp32，請用最上面的 `idf.py -B build-esp32 build`。

對Copilot說這樣可以就是可以，我對它非常的信任，因為它會幫我處理好依賴問題，我相信你各位一定不會有問題的對吧<br>對吧?

## Chuniio.dll

我想大家都有gcc吧，執行這段指令：

```bash
$oldPath = $env:PATH; $env:PATH = 'C:\msys64\mingw32\bin;' + $oldPath; & 'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static. $code = $LASTEXITCODE; & 'C:\msys64\mingw32\bin\objdump.exe' -f .\chuniio\chuniio.dll | Out-String; Write-Output ('exit=' + $code); $env:PATH = $oldPath
```

Hmmm也太長，感覺env很多餘?但我也不知道能不能改，或許大部分人執行這一行就好了?

```bash
'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio.dll .\chuniio\chuniio.c
```

我不太確定這樣對不對，AI都是跑上面的那個，反正你們應該比我聰明，就是編譯個dll對各位大佬來說有什麼難的🛐 <br>

~~好了，現在你有了chuniio.dll，把它放到你的Chunithm HDD裡面，路徑是：`bin/chuniio/chuniio.dll`，或者你可以把它放在任何地方，因為實際路徑是在segatools.ini裡設定的 :P~~

> **2026-12-03 更新：** 上面只會編出 32 位元的 DLL。CHUNITHM NEW 之後的版本，滑條是遊戲（32 位元）在讀，AIR / TEST / SERVICE / 投幣則是 amdaemon（64 位元）在讀。如果只給一個 32 位元 DLL（`path=`），segatools 會用 chu2to3 轉接，開機要多等 2～4 分鐘。現在建議 32 位元、64 位元各編一份：
>
> ```powershell
> & 'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio_x86.dll .\chuniio\chuniio.c
> & 'C:\msys64\ucrt64\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio_x64.dll .\chuniio\chuniio.c
> ```
>
> 64 位元那行用 MSYS2 的 `ucrt64` 或 `mingw64` 的 gcc 都可以（沒裝的話在 MSYS2 裡跑 `pacman -S mingw-w64-ucrt-x86_64-gcc`）。32 位元版負責開 COM 埠，再透過共享記憶體把資料交給 64 位元版，所以兩個要一起用。
>
> 編好之後把 `chuniio_x86.dll` 跟 `chuniio_x64.dll` 放進 Chunithm HDD 的 `bin/chuniio/`，或任何你喜歡的地方，實際路徑一樣是在 segatools.ini 裡設定 :P

現在來處理segatools.ini，修改以下設定：

```ini
[chuniio]

path={chuniio.dll的絕對路徑}

com_port={ESP32的COM數字部分}

baud_rate=2000000

auto_baud=1

debug_window=1

touch_deadzone=24 ; 痾我不知道這能幹嘛

touch_on_threshold=200 ; 阿

touch_off_threshold=70 ; 這

touch_scale=8 ; 救命啊codex

stale_timeout_ms=250 ; 我真的

air_higher_is_blocked=1 ; 跨

air_threshold=3400 ; ㄅㄜˊ

air_hysteresis=80 ; 阿阿阿阿阿

air1_threshold=3300 ; 終於有我能理解的了

air2_threshold=3400 ; 6個紅外線感測

air3_threshold=3600 ; 這是觸發上滑的值

air4_threshold=3700 ; 設定每個開關的類比值

air5_threshold=4050 ; 反正就是找到你手放在感測器中間的質就對了

air6_threshold=4060 ; 痾但測試的程式被蓋掉了 你們加油

[slider]
; 其實我不確定這要不要改，反正我這樣子用是ok的
enable=1
```

> **2026-12-03 更新：**
> - ~~`path={chuniio.dll的絕對路徑}`~~ → 如果你照上面編了兩個 DLL，改成下面這樣，`path=` 留空（我自己是這樣設的）：
>   ```ini
>   path=
>   path32={chuniio_x86.dll的絕對路徑}
>   path64={chuniio_x64.dll的絕對路徑}
>   ```
>   舊的 `path=` 單一 DLL 寫法還是能用，只是開機會比較慢。
> - ~~測試的程式被蓋掉了 你們加油~~ → 現在有 `scripts/sensor_monitor.py` 了。不用開遊戲就能即時看 6 個 IR 的原始 ADC 值（0～4095）跟 16 個觸控值，找每個 `airN_threshold` 方便很多（它會佔用 COM 埠，遊戲開著的時候不能用，用法見最上面）。

你說你沒有Chunithm HDD？ ~~也許你需要學習怎麼Google~~ 也許有一天我會讓它支援模擬器，但前提是我要知道有什麼模擬器，對我甚至不知道中二有沒有像maimai的AstroDX這種存在

# 硬體部分

目前版本支援 ~~8~~16鍵觸控輸入，使用 ESP32 + MPR121 觸控模組。 ~~為什麼不是16鍵？因為ESP32只有14個內建觸控腳位。我在等MPR121寄到，之後會做16鍵甚至32鍵版本。~~

耶我終於收到 MPR121ㄌ（大概等了一個禮拜qq），所以現在有16鍵版本了🥳。舊的8鍵版本（使用ESP32內建觸控GPIO）我放在這個 [branch](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/ESP32-on-board-touch-version-(8k))。

我用的零件如下：

|名稱|數量|
|---|---|
|~~ESP32-S3~~ 原版 ESP32（例如 ESP32-DevKitC）|1|
|MPR121 模組|2（如果你要做32鍵就3個）|
|紅外線LED|6|
|紅外線光電晶體管|6|
|1M歐姆電阻|6|
|33歐姆電阻|2|
|不同顏色的導線|7種顏色（8種會比較好，不管是用來區分IR或是觸控都很有用）|
|銅箔膠帶|一堆|
|Costco大箱子|1|
|紙|2|

## 觸控感測器
先把銅箔膠帶貼在壓克力或紙板上，做成一條長方形（我自己是34cm\*9cm，對應23吋1080P螢幕；官機大概45cm\*10cm，約32吋螢幕尺寸）。再用美工刀切成 ~~8~~16 塊彼此不導通的區域，然後每一塊焊一條導線：

<img src="./assets/IMG_4655.jpg" alt="觸控感應器範例">

~~你可以看到我以前每塊焊兩條線，是為了之後從8鍵切成16鍵，當時每塊只有一條真的在用。~~ <br>
焊好之後可以再貼一層霧面膠帶，摸起來會比較滑，類似霧面手機膜的觸感，這樣就不用戴手套打ㄌ <br>
接著把16條觸控線接到兩顆MPR121（要做32鍵的話接法和程式都要自己改，建議直接fork自己改）

但在接線前，先處理其中一顆MPR121的位址：你要把其中一顆的addr接地連線切斷，翻到背面，用美工刀割掉PCB裡面那條線，然後讓它短接到SDA，這樣我們就有兩顆：
- 沒割線的叫 **mpr121-1**
- 割線後短接到SDA的叫 **mpr121-2**

觸控線由左到右接法是：`mpr121-1` 的 0~11，再接 `mpr121-2` 的 0~3。兩顆的 SDA 都接 ESP32 ~~GPIO7~~ GPIO21，兩顆的 SCL 都接 ESP32 ~~GPIO8~~ GPIO22。這裡附一個跟我的程式碼一樣醜但勉強能看的圖（腳位已經改成原版 ESP32 的）：

```
ESP32---3V3(3.3V), GND to VCC, GND (這個應該不用畫吧)
     |-GPIO22-----------
     |          *       |
     GPIO21----------|  |
     /\  「-----*    |  |
     ADD SDA SCL    SDA SCL
    mpr121-2      mpr121-1
...,3,2,1,0 ___12,...,1,0
    \ \ | |//----|   / /
     \ \|///......../ /
      IIIIIIIIIIIIIIII

對那個星星是傳送門 應該看得懂吧
```

<img src="./assets/IMG_4786.jpg" alt="觸控感測器接線範例">

## 空中感測器
接下來是AIR感測器，這部分AI真的拉完了，它說IR光電晶體管需要一個大約30k歐姆的電阻來組上拉電阻，每個IR LED需要100歐姆的電阻，但我測試發現，它們之間的距離需要**每個IR光電晶體管需要 1M 歐姆的電阻**，**每個IR LED需要33歐姆（可能更低）**才能穩定運作。簡單來說，照AI說的做會得到一個拍照永遠沒曝光的照片，你根本不知道是手遮住了鏡頭還是沒有燈光。回到電路，我們需要讓LED和電晶體位在同一直線上面對面，為了讓它們對齊，我的方法是先在一張紙上畫出每個點（在同一條斜直線上，每個點之間的距離大約3公分，跟鄉民們差不多😯），然後把另一張紙完整貼在另一面，將它們對齊並朝向光源，把第一張紙的點描到第二張，就可以描出鏡像的位置，也就是兩邊會是對齊的樣子。把它們貼到紙箱的兩面（這就是為什麼我用Costco的紙箱，這樣我就不用自己製作兩跟支架之類的了），用你螺絲起子或筆之類尖尖的東西(像你的下面一樣)鑽孔，然後把紅外線 LED 和晶體管放進去。

<img src="./assets/IMG_4658.jpg" alt="紅外線感測器範例">

將所有GND(短腳)引腳焊接在一起，把兩側的IR LED的長腳分別焊接成一條線(共兩條)，然後每一個IR晶體管長腳焊上一條線。

<img src="./assets/IMG_4657.jpg" alt="紅外線感測器接線範例">

電路：
```
5V----------------33Ω電阻--左側LED VCC

      |         |-33Ω電阻--右側LED VCC

   1MΩ電阻(x6)                 |

    /     \                    |

GPIO13/12/14/27/26/25 IR光電電晶體1~6---GND
```
記得要把IR光電電晶體由下到上123456依序接~~GPIO9\~14~~ GPIO13、12、14、27、26、25（就是這個順序，不是照數字大小，見最上面的表），不要變成135246

這麼抽象，希望大家看得懂XD

<img src="./assets/IMG_4656.jpg" alt="所有電路">
OwO 你成功製作了一個土炮版中二手台🥳
<img src="./assets/IMG_4659.jpg" alt="成品">

最後，我自己錄了個示範影片兼S手元，打的是ラヴィ(Lavie)紫譜13，有98萬分，算是證明了這個土炮的東西有用(?，有興趣的話去看一下順便給我個讚:D 謝啦 [link](https://www.instagram.com/reel/DW_hd89kaQa/?utm_source=ig_web_copy_link&igsh=NTc4MTIwNjQ2YQ==)

# 已知問題
經過我幾天的遊玩下來，總結了一些我自己組出來有出現的問題:

首先觸控面板很常會出現被空氣按下或是斷觸的情況，GPT的說法是因為我接線太常導致電位的不穩定，那樣太長的線會變成一種天線(?) 總之如果你現在正在組裝，趁現在還來的及，盡可能讓mpr121跟觸控面板之間的線不要太長

GPT其實有給我兩種補救方式，一個是在面板背面接地(在我那片黑黑的底下貼一片銅箔膠帶然後連GND)，另一個是在mpr121跟面板的線之間連電阻，但我這裡測試都沒用:/

再來是有機率會發生其中一個mpr121連接的所有感測器沒有反應，這應該是啟動電壓不穩導致I2C不正常(應該?)，反正如果可以的話在mpr121的VCC跟GND上接個電容應該就好了

~~或者是，按下ESP32上的RST鍵，多按幾次到它正常就行😯(反正我就是這樣用:D)~~

> **2026-12-03 更新：** 韌體現在會每秒自動重新初始化連不上的 MPR121，讀取連續失敗 10 次也會重新初始化，所以理論上 I2C 斷掉會自己恢復，不用再狂按 RST（實際效果還在觀察）。如果一直沒恢復，用 `scripts/sensor_monitor.py` 看韌體印出的錯誤訊息，裡面會列出 SDA/SCL 腳位，以及 0x5A～0x5D 中哪些位址有回應，可以分辨是線接錯還是 ADD 沒接好。
>
> 另外，這次修掉的一個韌體 bug 會讓含有 0x0A 這個位元組的封包整包被丟掉（見[更新日誌](#更新日誌)），可能也是斷觸的原因之一，更新後可以再觀察看看。

# 參考資料
謝謝各位前輩大佬們留下的資源🛐⚡
https://github.com/Yona-W/OpeNITHM
https://github.com/Yona-W/OpeNITHM/issues/8
https://github.com/Sucareto/Arduino-Chunithm-Controller
https://github.com/whowechina/chu_pico
https://home.gamer.com.tw/artwork.php?sn=6049032

# 更新日誌

## 2026-12-03

以下是 `main`（ESP32-S3）跟 `ESP32-classic-16k`（原版 ESP32）兩個 branch 都有的更新。

### chuniio
- **32/64 位元分開載入**：可以用 `path32` / `path64` 各載一份 DLL。32 位元版（遊戲）開 COM 埠，並把封包放進共享記憶體；64 位元版（amdaemon）從共享記憶體讀。不用再走 chu2to3，開機不會多等 2～4 分鐘。舊的 `path=` 單一 DLL 寫法還是能用，只是開機比較慢。
- **API 版本升到 0x0102**：加了 LED 板的空實作（`chuni_io_led_init` / `chuni_io_led_set_colors`），讓 segatools 啟用 LED 板模擬。手台本身的燈目前還不會控制。
- **設定檔路徑**：先讀環境變數 `SEGATOOLS_CONFIG_PATH` 指定的檔案，沒設才讀 `.\segatools.ini`。
- **debug 視窗不會再卡住遊戲**：以前點到 debug 視窗（主控台進入「選取」模式）會讓遊戲沒有回應。現在 debug 視窗改用自己的主控台輸出，並關掉快速編輯模式。
- **CPU 用量**：序列埠讀取執行緒以前會吃滿一顆 CPU 核心，現在讀不到資料時會稍微等一下；滑條執行緒也從 `Sleep(0)` 改成 `Sleep(1)`。

### ESP32 韌體
- **修正封包被破壞**：以前序列輸出會把封包裡的 0x0A 自動換成 0x0D 0x0A，長度跟 checksum 就對不上，整包會被 chuniio 丟掉。
- **MPR121 自動重試**：初始化失敗會每秒重試，讀取連續失敗 10 次會重新初始化。失敗時會印出 SDA/SCL 腳位，以及 0x5A～0x5D 中哪些位址有回應。

### 工具
- 新增 `scripts/sensor_monitor.py`：不開遊戲就能即時看 16 個觸控值、6 個 IR 原始值，以及韌體印出的錯誤訊息。
- 新增一鍵安裝腳本（[`package/`](package)）：`install.bat` 把 chuniio 放進遊戲並設定 segatools.ini，`install-120fps.bat` / `install-60fps.bat` 順便切換 120fps / 60fps，`flash-firmware.bat` 燒韌體。
- 新增 `scripts/make_release.ps1`：一次編好 32/64 位元 chuniio，並把韌體跟腳本打包成 release zip。
- GitHub Releases 分成兩個包：[`v2.1-esp32s3`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32s3)（ESP32-S3）和 [`v2.1-esp32`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32)（原版 ESP32）。

### 其他
- 這個 branch 是原版 ESP32（非 S3）的版本，ESP32-S3 版在 [`main`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/main)。只有韌體腳位不同，chuniio 跟序列封包格式兩邊一樣。