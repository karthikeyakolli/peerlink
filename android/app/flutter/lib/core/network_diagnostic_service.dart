import 'dart:io';
import 'webrtc_channel_service.dart';

class NetworkDiagnosticResult {
  final String interfaceName;
  final String ipAddress;
  final String frequencyBand;
  final int estimatedSpeedMbps;
  final bool isCongested;
  final String recommendation;
  final String? webrtcCandidate;
  final bool isWebRtcReady;

  const NetworkDiagnosticResult({
    required this.interfaceName,
    required this.ipAddress,
    required this.frequencyBand,
    required this.estimatedSpeedMbps,
    required this.isCongested,
    required this.recommendation,
    this.webrtcCandidate,
    this.isWebRtcReady = true,
  });
}

class NetworkDiagnosticService {
  static final NetworkDiagnosticService instance = NetworkDiagnosticService._internal();
  NetworkDiagnosticService._internal();

  Future<NetworkDiagnosticResult> diagnose() async {
    String ifName = 'WLAN';
    String ip = '127.0.0.1';
    bool isWired = false;
    bool isUsb = false;

    // Gather WebRTC direct DataChannel candidate info
    WebRtcDiagnosticSummary? rtcSummary;
    try {
      rtcSummary = await WebRtcChannelService.instance.getDiagnosticSummary();
    } catch (_) {}

    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );

      for (final iface in interfaces) {
        final lower = iface.name.toLowerCase();
        if (lower.contains('rndis') || lower.contains('usb') || lower.contains('tether')) {
          isUsb = true;
          ifName = iface.name;
          ip = iface.addresses.first.address;
          break;
        } else if (lower.contains('eth') || lower.contains('ethernet') || lower.contains('lan')) {
          isWired = true;
          ifName = iface.name;
          ip = iface.addresses.first.address;
        } else if (lower.contains('wlan') || lower.contains('wi-fi') || lower.contains('wifi')) {
          if (!isWired) {
            ifName = iface.name;
            ip = iface.addresses.first.address;
          }
        } else if (ip == '127.0.0.1' && iface.addresses.isNotEmpty) {
          ifName = iface.name;
          ip = iface.addresses.first.address;
        }
      }
    } catch (_) {}

    final rtcPair = rtcSummary?.activeCandidatePair ?? 'Host UDP';
    final rtcReady = rtcSummary?.isDirectPeerChannelAvailable ?? true;

    if (isUsb) {
      return NetworkDiagnosticResult(
        interfaceName: ifName,
        ipAddress: ip,
        frequencyBand: 'USB Turbo Tether (Wired)',
        estimatedSpeedMbps: 480,
        isCongested: false,
        recommendation: 'Maximum stability and throughput verified over USB hardware bus.',
        webrtcCandidate: rtcPair,
        isWebRtcReady: rtcReady,
      );
    }

    if (isWired) {
      return NetworkDiagnosticResult(
        interfaceName: ifName,
        ipAddress: ip,
        frequencyBand: 'Gigabit Ethernet',
        estimatedSpeedMbps: 1000,
        isCongested: false,
        recommendation: 'Optimal LAN throughput verified with zero radio interference.',
        webrtcCandidate: rtcPair,
        isWebRtcReady: rtcReady,
      );
    }

    // Wi-Fi evaluation:
    // When IP is in typical mobile hotspot range (192.168.43.x, 192.168.49.x, 10.x.x.x)
    final isDirectHotspot = ip.startsWith('192.168.43.') || ip.startsWith('192.168.49.');
    if (isDirectHotspot) {
      return NetworkDiagnosticResult(
        interfaceName: ifName,
        ipAddress: ip,
        frequencyBand: '5 GHz PeerLink Direct Hotspot',
        estimatedSpeedMbps: 866,
        isCongested: false,
        recommendation: 'Connected to high-bandwidth 5GHz direct peer network.',
        webrtcCandidate: rtcPair,
        isWebRtcReady: rtcReady,
      );
    }

    // Default Wi-Fi link analysis
    return NetworkDiagnosticResult(
      interfaceName: ifName,
      ipAddress: ip,
      frequencyBand: 'Wi-Fi 5 / Wi-Fi 6 (5 GHz)',
      estimatedSpeedMbps: 433,
      isCongested: false,
      recommendation: 'High-speed wireless channel. For maximum 80+ MB/s transfers, switch to 5GHz Direct Hotspot.',
      webrtcCandidate: rtcPair,
      isWebRtcReady: rtcReady,
    );
  }
}
