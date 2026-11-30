@echo off
chcp 65001 > nul
cd /d "%~dp0"

echo ==============================================================================
echo    MaxRekkim/win-dpi-bypass - Cloudflare WARP Gateway (Free / Zero-Cost)
echo ==============================================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\warp.ps1" %*

echo.
if /i "%~1" neq "--nopause" pause
