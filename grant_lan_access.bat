@echo off
:: PeerLink LAN Firewall Access Configuration
:: Right-click this file and select "Run as administrator"

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo ========================================================
    echo ERROR: Administrator privileges required!
    echo Please right-click grant_lan_access.bat and choose
    echo "Run as administrator".
    echo ========================================================
    pause
    exit /b 1
)

echo ========================================================
echo PeerLink: Configuring Windows Firewall for LAN Access...
echo ========================================================

netsh advfirewall firewall delete rule name="PeerLink Portal (Port 8080)" >nul 2>&1
netsh advfirewall firewall delete rule name="PeerLink Mesh Transfer (TCP 53317, 50000-50010)" >nul 2>&1
netsh advfirewall firewall delete rule name="PeerLink Mesh Discovery (UDP 53317)" >nul 2>&1

netsh advfirewall firewall add rule name="PeerLink Portal (Port 8080)" dir=in action=allow protocol=TCP localport=8080 profile=private,domain,public
netsh advfirewall firewall add rule name="PeerLink Mesh Transfer (TCP 53317, 50000-50010)" dir=in action=allow protocol=TCP localport=53317,50000-50010 profile=private,domain,public
netsh advfirewall firewall add rule name="PeerLink Mesh Discovery (UDP 53317)" dir=in action=allow protocol=UDP localport=53317 profile=private,domain,public

echo.
echo [SUCCESS] Windows Firewall successfully configured!
echo Your PC is now accessible on your local network (LAN / Wi-Fi).
echo.
echo Local Area Network URL: http://192.168.1.3:8080/
echo.
pause
