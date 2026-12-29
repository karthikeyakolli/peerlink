$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $repoRoot "windows\app\flutter\build\windows\x64\runner\Release"
$nodeJar = Join-Path $repoRoot "windows\dist\peerlink-windows-1.0.0-rc1\lib\peerlink-windows-node.jar"
$outDir = Join-Path $repoRoot "dist_share\PeerLink-Windows-x64"
$zipPath = Join-Path $repoRoot "dist_share\peerlink-windows-x64.zip"

if (-not (Test-Path (Join-Path $releaseDir "peerlink.exe"))) {
  throw "Release build not found at $releaseDir\peerlink.exe"
}

if (Test-Path $outDir) {
  Remove-Item $outDir -Recurse -Force
}
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

# Copy full Flutter release output (peerlink.exe, DLLs, data/)
Copy-Item -Path (Join-Path $releaseDir "*") -Destination $outDir -Recurse -Force

# Ensure bundled local node JAR exists inside lib/
$libDir = Join-Path $outDir "lib"
New-Item -ItemType Directory -Path $libDir -Force | Out-Null
if (Test-Path $nodeJar) {
  Copy-Item -Path $nodeJar -Destination (Join-Path $libDir "peerlink-windows-node.jar") -Force
}

# Friendly double-click launcher (starts detached with correct working directory)
$launcherCmd = @"
@echo off
cd /d "%~dp0"
start "" "%~dp0peerlink.exe" %*
"@
Set-Content -Path (Join-Path $outDir "Launch PeerLink.cmd") -Value $launcherCmd -Encoding ASCII

# Optional 1-click Private LAN Firewall helper
$firewallCmd = @"
@echo off
echo Adding Windows Firewall rules for PeerLink on PRIVATE networks only...
net session >nul 2>&1
if %errorLevel% neq 0 (
  echo Requesting Administrator permission...
  powershell -Command "Start-Process '%~f0' -Verb RunAs"
  exit /b
)
set "EXE=%~dp0peerlink.exe"
netsh advfirewall firewall delete rule name="PeerLink App (Private)" >nul 2>&1
netsh advfirewall firewall add rule name="PeerLink App (Private)" dir=in action=allow program="%EXE%" profile=private enable=yes
netsh advfirewall firewall delete rule name="PeerLink LAN & HyperBeam TCP" >nul 2>&1
netsh advfirewall firewall add rule name="PeerLink LAN & HyperBeam TCP" dir=in action=allow protocol=TCP localport=8765,8766,45821 profile=private enable=yes
netsh advfirewall firewall delete rule name="PeerLink Discovery UDP" >nul 2>&1
netsh advfirewall firewall add rule name="PeerLink Discovery UDP" dir=in action=allow protocol=UDP localport=5353,45822,45824 profile=private enable=yes
echo.
echo Done! PeerLink is allowed on Private Wi-Fi/Hotspot networks.
pause
"@
Set-Content -Path (Join-Path $outDir "Allow LAN & HyperBeam Firewall.cmd") -Value $firewallCmd -Encoding ASCII

# Crisp Quick-Start README
$readme = @"
PeerLink for Windows (Portable x64 - v1.1.3 / dc969c2)
======================================================

How to run:
1. Extract the ENTIRE folder anywhere (e.g. Desktop or C:\Apps\PeerLink).
2. Double-click "Launch PeerLink.cmd" (or "peerlink.exe").
   Do NOT move peerlink.exe out of this folder — it needs the DLLs and data\.

If nearby phones cannot see this PC over Wi-Fi:
- Make sure both devices are on the same Wi-Fi or Hotspot (set to Private network).
- Right-click "Allow LAN & HyperBeam Firewall.cmd" and run as Administrator.

Shortcuts:
- Ctrl+Shift+S : Quick-Send window
- Close button : Minimizes to the system tray (right-click tray icon -> Exit to quit)
- Ports used   : TCP 8765 (LAN), TCP 8766 (HyperBeam), UDP 5353 (mDNS), UDP 45824 (Beacon)

Note: This beta build is not yet Authenticode-signed. If Windows SmartScreen
appears, click "More info" -> "Run anyway".
"@
Set-Content -Path (Join-Path $outDir "README-Windows.txt") -Value $readme -Encoding UTF8

# Repackage clean ZIP containing PeerLink-Windows-x64\ root folder
if (Test-Path $zipPath) {
  Remove-Item $zipPath -Force
}
Compress-Archive -Path $outDir -DestinationPath $zipPath -Force

Write-Host "PACKAGED_FOLDER=$outDir"
Write-Host "PACKAGED_ZIP=$zipPath"
Get-Item $zipPath | Select-Object Name, Length, LastWriteTime
