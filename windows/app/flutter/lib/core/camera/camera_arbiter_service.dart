import 'dart:async';
import 'package:flutter/foundation.dart';

enum CameraClient {
  documentScanner,
  qrPairing,
}

class CameraLease {
  final CameraClient client;
  final VoidCallback onRevoke;
  final DateTime acquiredAt;

  CameraLease({
    required this.client,
    required this.onRevoke,
  }) : acquiredAt = DateTime.now();
}

/// Central arbiter for hardware camera access.
/// Strictly enforces Core Rule 6: QR pairing and document scanning must never compete
/// for camera resources; serialize camera ownership.
class CameraArbiterService with ChangeNotifier {
  CameraArbiterService._();
  static final CameraArbiterService instance = CameraArbiterService._();

  CameraLease? _currentLease;
  CameraLease? get currentLease => _currentLease;
  bool get hasActiveLease => _currentLease != null;
  CameraClient? get activeClient => _currentLease?.client;

  /// Acquires an exclusive lease on the camera hardware.
  /// If another client currently holds a lease, revokes it gracefully.
  Future<CameraLease> acquireCamera(
    CameraClient client, {
    required VoidCallback onRevoke,
  }) async {
    if (_currentLease != null && _currentLease!.client != client) {
      try {
        _currentLease!.onRevoke();
      } catch (e) {
        debugPrint('Error revoking camera lease for ${_currentLease!.client}: $e');
      }
      _currentLease = null;
      // Allow 200ms hardware settling time for OS drivers to release
      await Future.delayed(const Duration(milliseconds: 200));
    }

    _currentLease = CameraLease(client: client, onRevoke: onRevoke);
    notifyListeners();
    return _currentLease!;
  }

  /// Releases the camera lease when the client is done or disposed
  void releaseCamera(CameraLease lease) {
    if (_currentLease == lease) {
      _currentLease = null;
      notifyListeners();
    }
  }

  /// Force release all camera leases
  void forceReleaseAll() {
    if (_currentLease != null) {
      try {
        _currentLease!.onRevoke();
      } catch (_) {}
      _currentLease = null;
      notifyListeners();
    }
  }
}
