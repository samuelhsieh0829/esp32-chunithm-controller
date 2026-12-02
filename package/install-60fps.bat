@echo off
rem Same as install.bat, and switches the game back to 60fps mode (dipsw2=1, removes the dxvk 120 fps cap).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Fps 60 %*
echo.
pause
