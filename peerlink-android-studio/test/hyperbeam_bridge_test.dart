import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/platform/hyperbeam_bridge.dart';

void main() {
  group('HyperBeamStatus', () {
    test('parses native status map accurately', () {
      final status = HyperBeamStatus.fromMap({
        'running': true,
        'port': 8766,
        'saveDir': r'C:\Users\Test\Downloads\PeerLink',
        'activeTransfers': 2,
        'bytesSent': 1048576,
        'bytesReceived': 2097152,
        'lastError': '',
      });

      expect(status.running, isTrue);
      expect(status.port, 8766);
      expect(status.saveDir, r'C:\Users\Test\Downloads\PeerLink');
      expect(status.activeTransfers, 2);
      expect(status.bytesSent, 1048576);
      expect(status.bytesReceived, 2097152);
      expect(status.lastError, isNull);
    });

    test('preserves non-empty error string', () {
      final status = HyperBeamStatus.fromMap({
        'running': false,
        'port': 8766,
        'lastError': 'SHA-256 verification failed',
      });

      expect(status.running, isFalse);
      expect(status.lastError, 'SHA-256 verification failed');
    });
  });
}
