# PeerLink Firewall Authorization Script for LAN Access
# Grants inbound access on Windows Firewall for the HTTP Distribution Portal (8080)
# and PeerLink P2P Mesh direct transfer ports (TCP 53317, 50000-50010, UDP 53317).

param(
    [switch]$Elevate = $true
)

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    if ($Elevate) {
        Write-Host "Elevating privileges to configure Windows Firewall for PeerLink LAN access..." -ForegroundColor Cyan
        $scriptPath = $PSCommandPath
        Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" -Elevate:`$false"
        exit 0
    } else {
        Write-Error "Administrator privileges are required to configure Windows Firewall rules."
        exit 1
    }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " PeerLink: Configuring Windows Firewall Inbound Rules" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# Remove any existing rules with the same name to prevent duplicates
netsh advfirewall firewall delete rule name="PeerLink Portal (Port 8080)" | Out-Null
netsh advfirewall firewall delete rule name="PeerLink Mesh Transfer (TCP 53317, 50000-50010)" | Out-Null
netsh advfirewall firewall delete rule name="PeerLink Mesh Discovery (UDP 53317)" | Out-Null

# 1. HTTP Distribution Server (Port 8080)
netsh advfirewall firewall add rule name="PeerLink Portal (Port 8080)" dir=in action=allow protocol=TCP localport=8080 profile=private,domain,public
Write-Host "[√] Inbound Rule Added: TCP 8080 (Web Distribution Portal)" -ForegroundColor Green

# 2. P2P Mesh Direct Data Transfer (TCP 53317, 50000-50010)
netsh advfirewall firewall add rule name="PeerLink Mesh Transfer (TCP 53317, 50000-50010)" dir=in action=allow protocol=TCP localport=53317,50000-50010 profile=private,domain,public
Write-Host "[√] Inbound Rule Added: TCP 53317, 50000-50010 (P2P Mesh Transfer)" -ForegroundColor Green

# 3. P2P Mesh Local Discovery (UDP 53317)
netsh advfirewall firewall add rule name="PeerLink Mesh Discovery (UDP 53317)" dir=in action=allow protocol=UDP localport=53317 profile=private,domain,public
Write-Host "[√] Inbound Rule Added: UDP 53317 (P2P Local Discovery)" -ForegroundColor Green

Write-Host "`nAll PeerLink LAN access rules successfully configured in Windows Firewall!" -ForegroundColor Cyan
Write-Host "Local Area Network URL: http://192.168.1.3:8080/" -ForegroundColor Yellow
