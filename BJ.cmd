@echo off
chcp 65001 >nul
rem BJ Folder Meta - GUI launcher
start "" powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0BJFolderMeta.ps1"
