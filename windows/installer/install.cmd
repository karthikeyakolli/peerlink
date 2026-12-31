@echo off
setlocal
title PeerLink Setup
set "INSTALL_DIR=%LOCALAPPDATA%\Programs\PeerLink"
set "ZIP_FILE=%~dp0peerlink-windows-x64.zip"

echo.
echo ============================================
echo   Installing PeerLink for Windows (x64)...
echo ============================================
echo Target: %INSTALL_DIR%
echo.

if not exist "%ZIP_FILE%" (
  echo [ERROR] Bundle peerlink-windows-x64.zip not found next to installer.
  pause
  exit /b 1
)

taskkill /F /IM peerlink.exe >nul 2>&1
if not exist "%INSTALL_DIR%" mkdir "%INSTALL_DIR%"

echo Extracting PeerLink files...
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ^
  "try { Expand-Archive -LiteralPath $env:ZIP_FILE -DestinationPath $env:INSTALL_DIR -Force -ErrorAction Stop } catch { Write-Error $_.Exception.Message; exit 1 }"

if errorlevel 1 (
  echo [ERROR] Failed to extract PeerLink files.
  pause
  exit /b 1
)

echo Creating Desktop and Start Menu shortcuts...
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ^
  "$ws = New-Object -ComObject WScript.Shell; " ^
  "$target = Join-Path $env:INSTALL_DIR 'peerlink.exe'; " ^
  "$desk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'PeerLink.lnk'; " ^
  "$s1 = $ws.CreateShortcut($desk); $s1.TargetPath = $target; $s1.WorkingDirectory = $env:INSTALL_DIR; $s1.IconLocation = $target + ',0'; $s1.Save(); " ^
  "$startDir = [Environment]::GetFolderPath('Programs'); " ^
  "$start = Join-Path $startDir 'PeerLink.lnk'; " ^
  "$s2 = $ws.CreateShortcut($start); $s2.TargetPath = $target; $s2.WorkingDirectory = $env:INSTALL_DIR; $s2.IconLocation = $target + ',0'; $s2.Save();"

echo Launching PeerLink...
start "" /D "%INSTALL_DIR%" "%INSTALL_DIR%\peerlink.exe"
exit /b 0

