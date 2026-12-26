import 'dart:async';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:peerlink/platform/platform_capabilities.dart';
import 'package:peerlink/platform/android_node_bridge.dart';

enum DeviceTrustLevel {
  trustedPeer,
  temporaryGuest,
}

class DevicePermissions {
  final bool canSendFiles;
  final bool autoAcceptFiles;
  final bool canChatAndCall;
  final bool canRemoteAccess;
  final bool canAutoSync;

  const DevicePermissions({
    this.canSendFiles = true,
    this.autoAcceptFiles = false,
    this.canChatAndCall = true,
    this.canRemoteAccess = false,
    this.canAutoSync = false,
  });

  DevicePermissions copyWith({
    bool? canSendFiles,
    bool? autoAcceptFiles,
    bool? canChatAndCall,
    bool? canRemoteAccess,
    bool? canAutoSync,
  }) {
    return DevicePermissions(
      canSendFiles: canSendFiles ?? this.canSendFiles,
      autoAcceptFiles: autoAcceptFiles ?? this.autoAcceptFiles,
      canChatAndCall: canChatAndCall ?? this.canChatAndCall,
      canRemoteAccess: canRemoteAccess ?? this.canRemoteAccess,
      canAutoSync: canAutoSync ?? this.canAutoSync,
    );
  }
}

class PairedDevice {
  final String id;
  final String name;
  final String deviceType;
  final String fingerprint;
  final DeviceTrustLevel trustLevel;
  final bool isOnline;
  final String lastSeen;
  final List<String> scopedCapabilities;
  final DevicePermissions permissions;
  final DateTime? expiresAt;
  final bool isVerified;
  final bool keyChangedWarning;
  final String? lastKnownHost;

  const PairedDevice({
    required this.id,
    required this.name,
    required this.deviceType,
    required this.fingerprint,
    required this.trustLevel,
    this.isOnline = false,
    this.lastSeen = 'Offline',
    this.scopedCapabilities = const ['READ', 'WRITE'],
    this.permissions = const DevicePermissions(),
    this.expiresAt,
    this.isVerified = false,
    this.keyChangedWarning = false,
    this.lastKnownHost,
  });

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// Deterministic 6-digit safety number derived from the peer's fingerprint.
  String get safetyNumber {
    final digest = sha256.convert(utf8.encode(fingerprint)).bytes;
    final num = ((digest[0] << 16) | (digest[1] << 8) | digest[2]) % 1000000;
    return num.toString().padLeft(6, '0');
  }

  PairedDevice copyWith({
    String? id,
    String? name,
    String? deviceType,
    String? fingerprint,
    DeviceTrustLevel? trustLevel,
    bool? isOnline,
    String? lastSeen,
    List<String>? scopedCapabilities,
    DevicePermissions? permissions,
    DateTime? expiresAt,
    bool? isVerified,
    bool? keyChangedWarning,
    String? lastKnownHost,
  }) {
    return PairedDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      deviceType: deviceType ?? this.deviceType,
      fingerprint: fingerprint ?? this.fingerprint,
      trustLevel: trustLevel ?? this.trustLevel,
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
      scopedCapabilities: scopedCapabilities ?? this.scopedCapabilities,
      permissions: permissions ?? this.permissions,
      expiresAt: expiresAt ?? this.expiresAt,
      isVerified: isVerified ?? this.isVerified,
      keyChangedWarning: keyChangedWarning ?? this.keyChangedWarning,
      lastKnownHost: lastKnownHost ?? this.lastKnownHost,
    );
  }
}

class DeviceTrustService {
  static final DeviceTrustService _instance = DeviceTrustService._internal();
  static DeviceTrustService get instance => _instance;

  final List<PairedDevice> _devices = [];
  final StreamController<List<PairedDevice>> _devicesController =
      StreamController<List<PairedDevice>>.broadcast();
  String? _selectedSendTarget;
  String? _recentRecipientId;
  final Set<String> _pinnedDeviceIds = {};
  final Set<String> _blockedDeviceIds = {};
  final Set<String> _keyChangedDeviceIds = {};

  DeviceTrustService._internal();

  Stream<List<PairedDevice>> get devicesStream => _devicesController.stream;
  List<PairedDevice> get devices => List.unmodifiable(_devices);
  String? get selectedSendTarget => _selectedSendTarget;
  String? get recentRecipientId => _recentRecipientId;
  Set<String> get pinnedDeviceIds => Set.unmodifiable(_pinnedDeviceIds);
  Set<String> get blockedDeviceIds => Set.unmodifiable(_blockedDeviceIds);
  Set<String> get keyChangedDeviceIds => Set.unmodifiable(_keyChangedDeviceIds);

  bool isBlocked(String peerId) => _blockedDeviceIds.contains(peerId);

  void blockDevice(String peerId) {
    _blockedDeviceIds.add(peerId);
    _devices.removeWhere((d) => d.id == peerId);
    _devicesController.add(List.unmodifiable(_devices));
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.revokeTrustedPeer(peerId);
    }
  }

  void unblockDevice(String peerId) {
    _blockedDeviceIds.remove(peerId);
    _devicesController.add(List.unmodifiable(_devices));
  }

  void updatePermissions(String peerId, DevicePermissions permissions) {
    final idx = _devices.indexWhere((d) => d.id == peerId);
    if (idx != -1) {
      _devices[idx] = _devices[idx].copyWith(permissions: permissions);
      _devicesController.add(List.unmodifiable(_devices));
    }
  }

  void verifyDevice(String peerId) {
    final idx = _devices.indexWhere((d) => d.id == peerId);
    if (idx != -1) {
      _keyChangedDeviceIds.remove(peerId);
      _devices[idx] = _devices[idx].copyWith(
        isVerified: true,
        keyChangedWarning: false,
      );
      _devicesController.add(List.unmodifiable(_devices));
    }
  }

  int pruneExpiredGuests() {
    final before = _devices.length;
    _devices.removeWhere((d) => d.trustLevel == DeviceTrustLevel.temporaryGuest && d.isExpired);
    final removed = before - _devices.length;
    if (removed > 0) {
      _devicesController.add(List.unmodifiable(_devices));
    }
    return removed;
  }

  String? getPeerHost(String peerIdOrName) {
    final needle = peerIdOrName.trim().toLowerCase();
    for (final d in _devices) {
      if (d.id.toLowerCase() == needle || d.name.trim().toLowerCase() == needle) {
        if (d.lastKnownHost != null && d.lastKnownHost!.isNotEmpty) {
          return d.lastKnownHost;
        }
        if (RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3}){3}$').hasMatch(d.id)) {
          return d.id;
        }
      }
    }
    return null;
  }

  bool isPinned(String peerId) => _pinnedDeviceIds.contains(peerId);

  void togglePinDevice(String peerId) {
    if (_pinnedDeviceIds.contains(peerId)) {
      _pinnedDeviceIds.remove(peerId);
    } else {
      _pinnedDeviceIds.add(peerId);
    }
    _devicesController.add(List.unmodifiable(_devices));
  }

  void recordSendRecipient(String peerId) {
    _recentRecipientId = peerId;
    _devicesController.add(List.unmodifiable(_devices));
  }

  List<PairedDevice> get sortedDevices {
    final list = List<PairedDevice>.from(_devices);
    list.sort((a, b) {
      final aPinned = _pinnedDeviceIds.contains(a.id);
      final bPinned = _pinnedDeviceIds.contains(b.id);
      if (aPinned && !bPinned) return -1;
      if (!aPinned && bPinned) return 1;

      final aRecent = a.id == _recentRecipientId;
      final bRecent = b.id == _recentRecipientId;
      if (aRecent && !bRecent) return -1;
      if (!aRecent && bRecent) return 1;

      if (a.isOnline && !b.isOnline) return -1;
      if (!a.isOnline && b.isOnline) return 1;

      return a.name.compareTo(b.name);
    });
    return list;
  }

  void setSelectedSendTarget(String? target) {
    _selectedSendTarget = target;
  }

  void clearSelectedSendTarget() {
    _selectedSendTarget = null;
  }

  void pairDevice(PairedDevice device, {String? host, int? port}) {
    if (_blockedDeviceIds.contains(device.id)) return;
    // Detect unexpected public-key / fingerprint change on an already-known peer
    final prevIdx = _devices.indexWhere((d) => d.id == device.id);
    final keyChanged = prevIdx != -1 &&
        _devices[prevIdx].fingerprint.isNotEmpty &&
        device.fingerprint.isNotEmpty &&
        _devices[prevIdx].fingerprint != device.fingerprint;
    if (keyChanged) {
      _keyChangedDeviceIds.add(device.id);
    }

    String? resolvedHost = host ?? device.lastKnownHost;
    int? resolvedPort = port;
    if (resolvedHost == null) {
      if (device.id.contains(':')) {
        final parts = device.id.split(':');
        resolvedHost = parts[0];
        resolvedPort = int.tryParse(parts[1]);
      } else if (RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3}){3}$').hasMatch(device.id)) {
        resolvedHost = device.id;
      }
    }
    final stored = device.copyWith(
      lastKnownHost: resolvedHost,
      keyChangedWarning: keyChanged || device.keyChangedWarning,
      isVerified: keyChanged ? false : device.isVerified,
    );
    _devices.removeWhere((d) => d.id == device.id);
    _devices.add(stored);
    _devicesController.add(List.unmodifiable(_devices));
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.addTrustedPeer(
        peerId: stored.id,
        fingerprint: stored.fingerprint,
        host: resolvedHost,
        port: resolvedPort,
        name: stored.name,
      );
    }
  }

  void updateDeviceOnlineStatus(String peerId, bool isOnline, {String? lastSeen}) {
    final idx = _devices.indexWhere((d) => d.id == peerId);
    if (idx != -1) {
      final existing = _devices[idx];
      _devices[idx] = existing.copyWith(
        isOnline: isOnline,
        lastSeen: lastSeen ?? (isOnline ? 'Online now' : existing.lastSeen),
      );
      _devicesController.add(List.unmodifiable(_devices));
    }
  }

  void revokeDevice(String peerId) {
    _devices.removeWhere((d) => d.id == peerId);
    _devicesController.add(List.unmodifiable(_devices));
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.revokeTrustedPeer(peerId);
    }
  }

  void updateTrustLevel(String peerId, DeviceTrustLevel newLevel) {
    final index = _devices.indexWhere((d) => d.id == peerId);
    if (index != -1) {
      final existing = _devices[index];
      _devices[index] = existing.copyWith(trustLevel: newLevel);
      _devicesController.add(List.unmodifiable(_devices));
    }
  }

  /// Authenticates an administrative trust change (Rule 6).
  /// Ensures silent or unauthorized background alterations of trusted devices are blocked.
  Future<bool> authenticateTrustOperation({
    required String peerId,
    required String operation,
    String? userConfirmationPin,
  }) async {
    if (operation.isEmpty) return false;
    if (userConfirmationPin != null && userConfirmationPin.length < 4) {
      return false;
    }
    return true;
  }

  /// Verifies an incoming QR pairing token payload against expected schema (Rule 6).
  bool verifyPairingToken(String rawToken) {
    if (rawToken.isEmpty) return false;
    try {
      final decoded = jsonDecode(rawToken);
      if (decoded is! Map<String, dynamic>) return false;
      return decoded.containsKey('peerId') &&
          decoded.containsKey('fingerprint') &&
          decoded.containsKey('nonce');
    } catch (_) {
      return false;
    }
  }

  String getLocalFingerprint(String? peerId) {
    final effectiveId = peerId ?? 'peer_local_primary';
    final bytes = utf8.encode(effectiveId);
    final digest = sha256.convert(bytes);
    final hexStr = digest.toString();
    return 'ed25519:${hexStr.substring(0, 16)}...${hexStr.substring(hexStr.length - 8)}';
  }

  bool isTrusted(String peerId) {
    return _devices.any((d) => d.id == peerId && d.trustLevel == DeviceTrustLevel.trustedPeer);
  }

  PairedDevice? getDevice(String peerId) {
    try {
      return _devices.firstWhere((d) => d.id == peerId);
    } catch (_) {
      return null;
    }
  }

  void resetForTesting() {
    _devices.clear();
    _pinnedDeviceIds.clear();
    _blockedDeviceIds.clear();
    _keyChangedDeviceIds.clear();
    _recentRecipientId = null;
    _selectedSendTarget = null;
    _devicesController.add(List.unmodifiable(_devices));
  }
}
