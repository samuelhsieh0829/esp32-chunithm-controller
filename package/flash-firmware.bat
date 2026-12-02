@echo off
rem Flashes the firmware in the firmware folder onto the ESP32 (needs Python; installs esptool if missing).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0flash-firmware.ps1" %*
echo.
pause
