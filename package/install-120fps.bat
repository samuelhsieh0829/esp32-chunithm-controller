@echo off
rem Same as install.bat, plus 120fps mode (dipsw2=0, SP cabinet dipsw3=0, borderless window, dxvk 120 fps cap).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Fps 120 %*
echo.
pause
