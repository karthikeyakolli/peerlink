import 'dart:io';

/// Utility for discovering real local network interfaces and IP addresses
/// for zero-config Wi-Fi / LAN P2P operations.
class NetworkUtils {
  static final RegExp _wgTokenRegex = RegExp(r'(^|[^a-z0-9])wg\d*($|[^a-z0-9])');

  /// Returns true when the adapter/interface name represents a virtual,
  /// hypervisor, container, packet-capture, loopback, Bluetooth, or VPN adapter
  /// that should not be prioritized over physical LAN interfaces.
  static bool isVirtualOrVpnInterfaceName(String interfaceName) {
    final name = interfaceName.toLowerCase();
    const keywords = [
      'vethernet',
      'wsl',
      'hyper-v',
      'vmware',
      'virtualbox',
      'vbox',
      'docker',
      'tailscale',
      'wireguard',
      'zerotier',
      'tap',
      'tun',
      'vpn',
      'bluetooth',
      'npcap',
      'loopback',
    ];
    for (final kw in keywords) {
      if (name.contains(kw)) return true;
    }
    return _wgTokenRegex.hasMatch(name);
  }

  /// Returns true for Windows Mobile Hotspot default subnet (`192.168.137.x`).
  static bool isWindowsHotspotIp(String ip) => ip.startsWith('192.168.137.');

  static int _interfacePriority(String interfaceName, String ip) {
    final name = interfaceName.toLowerCase();
    final isVirtual = isVirtualOrVpnInterfaceName(name);
    final isHotspot = isWindowsHotspotIp(ip);
    final isPrivate = _isRfc1918PrivateAddress(ip);

    // Virtual/VPN adapters always sort last (except explicit hotspot subnet).
    if (isVirtual && !isHotspot) {
      return isPrivate ? 90 : 100;
    }

    // Physical adapter priority: USB/RNDIS > Wi-Fi > Ethernet > 192.168.137.x hotspot.
    if (name.contains('rndis') || name.contains('usb') || name.contains('tether')) {
      return isPrivate ? 10 : 15;
    }
    if (!isHotspot &&
        (name.contains('wi-fi') ||
            name.contains('wifi') ||
            name.contains('wlan') ||
            name.contains('swlan') ||
            name.startsWith('ap'))) {
      return isPrivate ? 20 : 25;
    }
    if (!isHotspot &&
        (name.contains('eth') || name.contains('ethernet') || name.startsWith('en'))) {
      return isPrivate ? 30 : 35;
    }
    if (isHotspot) {
      return 40;
    }
    if (isPrivate) {
      return 50;
    }
    return 60;
  }

  /// Returns all non-loopback, non-APIPA IPv4 addresses sorted by interface priority
  /// (physical USB/RNDIS > Wi-Fi > Ethernet > 192.168.137.x hotspot; virtual/VPN last).
  static Future<List<String>> getAllCandidateLanIps() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      final candidates = <({String ip, int priority})>[];
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          final ip = addr.address;
          if (addr.isLoopback || ip.startsWith('127.') || ip.startsWith('169.254.')) {
            continue;
          }
          candidates.add((
            ip: ip,
            priority: _interfacePriority(interface.name, ip),
          ));
        }
      }
      candidates.sort((a, b) => a.priority.compareTo(b.priority));
      final seen = <String>{};
      final result = <String>[];
      for (final c in candidates) {
        if (seen.add(c.ip)) {
          result.add(c.ip);
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  /// Returns the device's authoritative local private IPv4 address on Wi-Fi or LAN.
  /// Ignores loopback, APIPA (169.254.x.x), and inactive interfaces, and prioritizes
  /// physical non-virtual adapters (USB/RNDIS > Wi-Fi > Ethernet > 192.168.137.x hotspot).
  static Future<String> getLocalIpAddress() async {
    final candidates = await getAllCandidateLanIps();
    if (candidates.isNotEmpty) {
      return candidates.first;
    }
    return '127.0.0.1';
  }

  static bool _isRfc1918PrivateAddress(String ip) {
    if (ip.startsWith('192.168.')) return true;
    if (ip.startsWith('10.')) return true;
    if (ip.startsWith('172.')) {
      final parts = ip.split('.');
      if (parts.length >= 2) {
        final second = int.tryParse(parts[1]) ?? 0;
        if (second >= 16 && second <= 31) return true;
      }
    }
    return false;
  }
}
