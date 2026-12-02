@echo off
rem Drag the game's bin folder onto this file (or put this whole folder inside bin and double-click).
rem Copies chuniio_x86.dll / chuniio_x64.dll and writes the [chuniio] settings into segatools.ini.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
