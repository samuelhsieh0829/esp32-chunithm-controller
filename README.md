# ESP32 Penguin Controller
A 16 keys chunithm controller using ~~ESP32-S3~~ the original ESP32 (non-S3) <br>
如果你想看中文版 [這裡](README-TW.md)


> [!IMPORTANT]
> **This branch is for the original ESP32 only (ESP32-WROOM-32 / DevKitC, not the S3).** The ESP32-S3 version is on [`main`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/main). chuniio and the serial packet format are the same on both; only the firmware pins differ.
>
> The original text below was written for the S3: pins that differ are struck through and replaced with the original ESP32 pins. What changed in this update is in the [Changelog](#changelog) at the bottom, and parts of the original text affected by this update are also struck through, with the new instructions next to them.

## ESP32 (non-S3) wiring

| Function | ESP32 pin |
|---|---|
| MPR121 SDA (shared) | GPIO21 |
| MPR121 SCL (shared) | GPIO22 |
| mpr121-1 address | ADD to GND (0x5A) |
| mpr121-2 address | ADD to SDA (0x5C) |
| IR phototransistor 1 (bottom) | GPIO13 (ADC2_CH4) |
| IR phototransistor 2 | GPIO12 (ADC2_CH5) |
| IR phototransistor 3 | GPIO14 (ADC2_CH6) |
| IR phototransistor 4 | GPIO27 (ADC2_CH7) |
| IR phototransistor 5 | GPIO26 (ADC2_CH9) |
| IR phototransistor 6 (top) | GPIO25 (ADC2_CH8) |

Notes:
- GPIO12 is a boot strapping pin and must be LOW at reset. The 1MΩ pull-up below is fine, but do **not** use a much stronger pull-up (e.g. 10k) or the board may not boot.
- The link still runs at 2000000 baud. Boards with an old **CP2102** (not CP2102N) USB-UART chip can't do 2M; use a CH340 / CP2102N board.

Build / flash (the target is pinned to esp32 in `CMakeLists.txt`; it uses its own build dir and `sdkconfig.esp32`, so it won't clobber main's S3 config. With the VSCode extension, pick the esp32 target, and fullclean first if `build/` was last built for the S3):

```bash
idf.py -B build-esp32 build
idf.py -B build-esp32 -p COM5 flash
```

Check the wiring without the game (needs `pip install pyserial`):

```bash
python scripts/sensor_monitor.py COM5 --reset
```

It shows the 16 touch values (left to right) and 6 raw IR ADC values (bottom to top) live, plus any MPR121 init errors.

# Software Part
Firstly, I use **vibe coding** (because I'm suck at coding C qq), so if you think the code is suck don't blame me, it's all GPT-5.3-Codex·Xhigh's and Opus 5.5's fault :D <br>

But whatever, it works well for me(yeah I ensure all commits is working version inside my environment), so if your's don't work, go ask AI :DDDDDD <br>

We got two parts: ESP32 firmware and chuniio, ESP32 read and output the raw values of touch panel and IR Phototransistors, and chuniio use serial to get them, process it into segatools readable value. I don't really know how dll injection works but again AI has done it and I can play my pjsk waiting for compile and flashing XD. <br>

## ESP32 Firmware
If you're using vscode, just install esp-idf, select your board(~~I'm using ESP32-S3-JTAG... but since I didn't use HID, any ESP32 would work I guess~~ on this branch, pick an original ESP32 board and the esp32 target) and COM port, open this folder as a project, and use the bottom button to build, flash, DONE🥳 If something doesn't work, like missing dependancy or missing me...(?how, go ask AI, or [samuelhsieh_ai](https://github.com/samuelhsieh0829/samuelhsieh)🗣️

~~If you trust me, download the [release package](artifacts\chunithm-release.zip) directly, and save your day! (though the generation of that package if by AI XD)~~

> **Update:** The firmware in that release package is the S3 build and won't flash onto an original ESP32, and its chuniio.dll is the old version from before this update. For the original ESP32, get [`chunithm-controller-v2.1-esp32.zip`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32) from GitHub Releases. It has the original ESP32 firmware, the 32/64-bit chuniio, and a few double-click scripts:
> - `flash-firmware.bat`: flashes the firmware (needs Python; offers to install esptool if it's missing)
> - `install.bat`: **drag the game's bin folder onto it** and it puts chuniio in place and sets up segatools.ini. It backs the file up first, and keeps touch / AIR values you already tuned.
> - `install-120fps.bat` / `install-60fps.bat`: same as `install.bat`, plus switching to 120fps / back to 60fps (120fps sets the SP cabinet mode and a borderless window, and caps DXVK at 120 fps in dxvk.conf if the game uses DXVK)
>
> Details are in the package's `README.txt`. The scripts' source is in [`package/`](package). To build it yourself, build the firmware with the steps at the top and chuniio as described below.

If you like cli, then type in some esp-idf command
```bash
idf.py set-target esp32s3
idf.py build
```

> **Update:** ~~`idf.py set-target esp32s3`~~ don't run this on this branch. The target is pinned to esp32 in `CMakeLists.txt`; use `idf.py -B build-esp32 build` from the top instead.
My copilot say it work, I trust him, thought I'm pretty sure it skip a lot of environment setup and would cause failure.

## Chuniio.dll
I assume you got a gcc, run this:
```bash
$oldPath = $env:PATH; $env:PATH = 'C:\msys64\mingw32\bin;' + $oldPath; & 'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio.dll .\chuniio\chuniio.c; $code = $LASTEXITCODE; & 'C:\msys64\mingw32\bin\objdump.exe' -f .\chuniio\chuniio.dll | Out-String; Write-Output ('exit=' + $code); $env:PATH = $oldPath
```
Hmmm kinda sus, maybe the only part you need is:
```bash
'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio.dll .\chuniio\chuniio.c
```
I'm not really sure how does it work, but AI always run the upper one, choose the one you like whatever. <br>

~~Alright now you have a chuniio.dll, place it into your Chunithm HDD, the path is: `bin/chuniio/chuniio.dll` or you can put it wherever you like bc you set the actual path in segatools.ini :P~~

> **2026-12-03 update:** The commands above only build a 32-bit DLL. On CHUNITHM NEW and later, the slider is read by the game (32-bit), while AIR / TEST / SERVICE / coin are read by amdaemon (64-bit). With a single 32-bit DLL (`path=`), segatools bridges it through chu2to3, which adds 2~4 minutes to startup. Build both a 32-bit and a 64-bit DLL instead:
>
> ```powershell
> & 'C:\msys64\mingw32\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio_x86.dll .\chuniio\chuniio.c
> & 'C:\msys64\ucrt64\bin\gcc.exe' -shared -O2 -Wall -Wextra -std=c11 -static-libgcc -o .\chuniio\chuniio_x64.dll .\chuniio\chuniio.c
> ```
>
> For the 64-bit one, the gcc from MSYS2's `ucrt64` or `mingw64` both work (if you don't have it, run `pacman -S mingw-w64-ucrt-x86_64-gcc` in MSYS2). The 32-bit DLL opens the COM port and passes the data to the 64-bit DLL through shared memory, so the two must be used together.
>
> Then put `chuniio_x86.dll` and `chuniio_x64.dll` into your Chunithm HDD's `bin/chuniio/`, or wherever you like, since the actual paths are still set in segatools.ini :P

Now time to set you segatools.ini, you have to change these settings below:
```ini
[chuniio]
; Uncomment this if you have custom chuniio implementation comprised of a single 32bit DLL.
; (will use chu2to3 engine internally)
path={Your chuniio.dll absolute path}
com_port={Your ESP32 COM PORT in integer}
baud_rate=2000000
auto_baud=1
debug_window=1
touch_deadzone=24 ; uhhh idk how to change it
touch_on_threshold=200 ; This one either
touch_off_threshold=70 ; ...?
touch_scale=8 ; AI help me pls
stale_timeout_ms=250 ; ?
air_higher_is_blocked=1 ; ?
air_threshold=3400 ; ?
air_hysteresis=80 ; ?
air1_threshold=3300 ; Finally something I understand
air2_threshold=3400 ; You got 6 IR right?
air3_threshold=3600 ; It stands for the value to trigger air switch
air4_threshold=3700 ; Set the ADC value of each one (raw value could be 0~4095)
air5_threshold=4050 ; You can test it by...
air6_threshold=4060 ; Oh I don't have that file saved, go to your test mode and try

[slider]
; Not sure if it's needed
enable=1
```

> **2026-12-03 update:**
> - ~~`path={Your chuniio.dll absolute path}`~~ → if you built both DLLs as above, use this instead and leave `path=` empty (that's how I set mine):
>   ```ini
>   path=
>   path32={Your chuniio_x86.dll absolute path}
>   path64={Your chuniio_x64.dll absolute path}
>   ```
>   The old single-DLL `path=` setup still works, it just starts up slower.
> - ~~Oh I don't have that file saved, go to your test mode and try~~ → there is one now: `scripts/sensor_monitor.py`. It shows the 6 raw IR ADC values (0~4095) and the 16 touch values live without starting the game, which makes finding each `airN_threshold` much easier (it holds the COM port, so close the game first; usage is at the top).

You say you don't have Chunithm HDD? ~~Maybe you need to learn how to google~~ Maybe someday I will make it supports some simulator thought I don't even know any one just now.

# Hardware Part
The current version supports ~~8~~16 keys touch input using ESP32 + 2 mpr121 module, ~~why not 16? ESP32 only has 14 built-in touch pins. I'm waiting for my mpr121 shipping, after that I'll make a 16 keys version or even 32 keys depends on my time to solder another 16 wires and make it not look like a mess😵‍💫~~

Yeah I finally got my mpr121 after almost one week of shipping, so here is the 16k version🥳, the old 8k version that uses onboard touch GPIO, I made a [branch](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/ESP32-on-board-touch-version-(8k)) for this
 
So the component I use is here:
|name|quantity|
|---|---|
|~~ESP32-S3~~ original ESP32 (e.g. ESP32-DevKitC)|1|
|mpr121 module|2 (if you want to make 32k then 3)|
|IR LED|6|
|IR Phototransistor|6|
|1M ohm resistor|6|
|33 ohm resistor|2|
|Diff colors Wires|7 (8 would be ideal)|
|copper tape|a lot|
|Random Costco box|1|
|Paper|2|

Paste your copper tape on a surface like acrylic or cardboard in the shape of rectangle (about 34cm\*9cm for my 23 inch 1080P monitor or 45cm\*10cm to fit the official size, about a 32 inch monitor), use a knife to split them into ~~8~~16 indepandent pieces not conducting each others, and then solder each pieces of them to wires:
<img src="./assets/IMG_4785.jpg" alt="Touch sensor example">
~~As you can see, I soldered two wires to each one parts, it is for the future to cut them into 16 parts, every part only has one wire working now. After that, wire these 8 wires to the GPIO 1 to 8 from left to right.~~ <br>
After that, you can paste a second layer of matte tape for better touch feeling(as smooth as you wear gloves, just like that) <br>
And then connect these wires to two mpr121s (if you want to make 32k then your wiring may be different, and it would also have to change some code, so you don't need to follow my instruction, just make yourself a fork for this), but before doing so, you need to cut one of mpr121's addr grounded connection, it is for its I2C address, flip it to its back side and use a knife to cut of the string inside the PCB, and the cut one should short addr(ADD) pin and sda pin. Ok now we have two mpr121, we call **the one who didn't cut** "mpr121-1", and the **one short to sda** "mpr121-2", wire the touch panel, from left to right is "mpr121-1"s 0~11 and "mpr121-2"s 0~3, both SDA connect to ESP32 ~~GPIO7~~ GPIO21, both SCL connect to ESP32 ~~GPIO8~~ GPIO22, and here is a very ugly graph (pins already changed to the original ESP32's):
```
ESP32---3V3(3.3V), GND to VCC, GND (I don't need to draw it right?)
       |-GPIO22-----------
       |         *        |
      GPIO21----------|  |
       /\ 「-----*     |  |
     ADD SDA SCL     SDA SCL
      mpr121-2      mpr121-1
...,  3,2,1,0 ___12,...,1,0
      \ \ | |//----|   / /
       \ \|///......../ /
        IIIIIIIIIIIIIIII

```
<img src="./assets/IMG_4786.jpg" alt="Touch sensor wiring example">
Next up is AIR sersor, this part I really hate AI, it says IR phototransistor requires about 30k ohm resistor to make the pull-up resistor circuit, and 100 ohm for each IR LED, but as I test, the distance of those requires **1M ohm each for IR phototransistor** and **33 ohm for IR LED (maybe less)** to make it possible to stably work, in simple words, AI provides a value that IR LED is too weak to let transistor even know it exists, and it acts like your hands is constantly on the air. So back to circuit, we need to let LEDs and transistors face to face(?, I mean they have to almost be in a same line, my method is to draw each point (in a same line, each distance about 3cm, just like yours😯) at a paper, and then cover the other side with another paper (to draw mirrored), align them and face to light, copy it, Done. Now paste it on both sides of your 3D cardboard box (that's why I use Costco box, I don't need to build a standing thing myself), use something to drill holes and put IR LEDs and transistors into these.
<img src="./assets/IMG_4658.jpg" alt="IR sensor example">
Solder all GND Pins all together, one vcc on LEDs for one side, one wire for one IR transistor
<img src="./assets/IMG_4657.jpg" alt="IR sensor example">
Circuit:
```
5V----------------33 resistor--Left side LED VCC
   |            |-33 resistor--right side LED VCC
1M resistor(x6)                            |
   /        \                              |
GPIO13/12/14/27/26/25  IR Phototransistor 1~6----------GND
```
Remember that connect the IR phototransistor for low to high is 1 to 6, mapping to ~~GPIO 9\~14~~ GPIO13, 12, 14, 27, 26, 25 (in exactly that order, not sorted by number; see the table at the top), don't do it wrong like 135246 or sth.

So abstracting, I guess you'll understand right?
<img src="./assets/IMG_4656.jpg" alt="All circuit">
OwO you just successfully make a chunithm controller🥳
<img src="./assets/IMG_4659.jpg" alt="Finished Product">

Also I have a video for showing this working, feel free to like it :D [link](https://www.instagram.com/reel/DW_hd89kaQa/?utm_source=ig_web_copy_link&igsh=NTc4MTIwNjQ2YQ==)

# Known Issue
So after days of playing, I realize some problem of the current design.
The biggest problem is that: Touch sensor sometimes bugged, ghost key and not responding happens a lot, GPT says its wire is too long, I may act like a mast(?), so if you see this, make sure the touch pannel's wire as close to mpr121 as possible.

Although it says it can be solved by adding ground to the pannel's back or adding resistor between wire and mpr121, they just don't work T_T

And the second issue is a part of mpr121's touch block may not work, it may caused by the unstable current from ESP32, and impact the I2C register of two mpr121s, so maybe add capacitors on mpr121's VCC and GND.

~~Or just keep clicking the RST button on ESP32 until it works XD (yeah thats how I solve all the issues)~~

> **2026-12-03 update:** The firmware now re-initialises an MPR121 that isn't responding every second, and also after 10 failed reads in a row, so a dropped I2C link should recover on its own without mashing RST (still being tested in practice). If it never recovers, run `scripts/sensor_monitor.py` and read the firmware's error message: it lists the SDA/SCL pins and which of 0x5A~0x5D answered, so you can tell a wiring mistake from a wrong ADD strap.
>
> Also, a firmware bug fixed in this update made any packet containing the byte 0x0A get dropped entirely (see the [Changelog](#changelog)). That may have been one cause of the missed touches, so it's worth checking again after updating.

# Resource references
https://github.com/Yona-W/OpeNITHM
https://github.com/Yona-W/OpeNITHM/issues/8
https://github.com/Sucareto/Arduino-Chunithm-Controller
https://github.com/whowechina/chu_pico
https://home.gamer.com.tw/artwork.php?sn=6049032

# Changelog

## 2026-12-03

These changes are on both the `main` (ESP32-S3) and `ESP32-classic-16k` (original ESP32) branches.

### chuniio
- **Separate 32/64-bit DLLs**: `path32` / `path64` can each load their own DLL. The 32-bit one (game) opens the COM port and puts each packet in shared memory; the 64-bit one (amdaemon) reads it from there. No more chu2to3, so no extra 2~4 minutes at startup. The old single-DLL `path=` setup still works, just slower to start.
- **API version 0x0102**: added no-op LED board functions (`chuni_io_led_init` / `chuni_io_led_set_colors`) so segatools enables LED board emulation. The controller's own lights aren't driven yet.
- **Config path**: reads the file named by the `SEGATOOLS_CONFIG_PATH` environment variable first, and falls back to `.\segatools.ini`.
- **Debug window no longer freezes the game**: clicking into the debug window (putting the console in "select" mode) used to make the game stop responding. The debug window now writes through its own console handle and turns off QuickEdit mode.
- **CPU usage**: the serial read thread used to spin a whole CPU core; it now waits briefly when there's no data. The slider thread also went from `Sleep(0)` to `Sleep(1)`.

### ESP32 firmware
- **Fixed corrupted packets**: serial output used to turn every 0x0A in a packet into 0x0D 0x0A, so the length and checksum no longer matched and chuniio dropped the whole packet.
- **MPR121 auto-retry**: a failed init is retried every second, and 10 failed reads in a row trigger a re-init. On failure it prints the SDA/SCL pins and which of 0x5A~0x5D answered.

### Tools
- Added `scripts/sensor_monitor.py`: view the 16 touch values, 6 raw IR values and the firmware's error messages live without the game.
- Added one-click install scripts ([`package/`](package)): `install.bat` puts chuniio into the game and sets up segatools.ini, `install-120fps.bat` / `install-60fps.bat` also switch to 120fps / back to 60fps, and `flash-firmware.bat` flashes the firmware.
- Added `scripts/make_release.ps1`: builds the 32/64-bit chuniio and packs it with the firmware and scripts into a release zip.
- GitHub Releases now come in two packages: [`v2.1-esp32s3`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32s3) (ESP32-S3) and [`v2.1-esp32`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/releases/tag/v2.1-esp32) (original ESP32).

### Other
- This branch is the original ESP32 (non-S3) version; the ESP32-S3 version is on [`main`](https://github.com/samuelhsieh0829/esp32-chunithm-controller/tree/main). Only the firmware pins differ; chuniio and the serial packet format are the same on both.