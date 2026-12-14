@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0设置右键菜单.ps1" -Uninstall
pause
