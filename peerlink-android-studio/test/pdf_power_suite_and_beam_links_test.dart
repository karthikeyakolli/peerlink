import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/expiring_beam_link_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pdf_beam_test_');
    ExpiringBeamLinkService.instance.resetForTesting();
  });

  tearDown(() {
    ExpiringBeamLinkService.instance.resetForTesting();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Task 4 — ExpiringBeamLinkService Suite', () {
    test('creates expiring link with PIN and enforces single-use auto-destruct', () {
      final dummyFile = File('${tempDir.path}/shared.zip')..writeAsStringSync('ZIP_DATA');

      final service = ExpiringBeamLinkService.instance;
      final link = service.createExpiringLink(dummyFile.path, ttl: const Duration(minutes: 5), pin: '1234');

      expect(link.token.length, 6);
      expect(link.pin, '1234');
      expect(link.isValid, isTrue);
      expect(link.isExpired, isFalse);
      expect(link.url.contains('/beam/${link.token}'), isTrue);

      // Access with invalid PIN should fail
      final invalid = service.validateAndConsume(link.token, pin: '9999');
      expect(invalid, isNull);

      // Access with valid PIN succeeds
      final consumed = service.validateAndConsume(link.token, pin: '1234');
      expect(consumed, isNotNull);
      expect(consumed!.existsSync(), isTrue);

      // Subsequent access on single-use link should now fail
      final secondTry = service.validateAndConsume(link.token, pin: '1234');
      expect(secondTry, isNull);
    });

    test('supports manual link revocation', () {
      final dummyFile = File('${tempDir.path}/doc.pdf')..writeAsStringSync('DATA');
      final service = ExpiringBeamLinkService.instance;
      final link = service.createExpiringLink(dummyFile.path);

      expect(link.isValid, isTrue);
      service.revokeLink(link.token);
      expect(link.isValid, isFalse);
      expect(link.isRevoked, isTrue);
    });
  });
}
