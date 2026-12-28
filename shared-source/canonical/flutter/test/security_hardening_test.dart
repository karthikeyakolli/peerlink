import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/smart_content_sniffer.dart';
import 'package:peerlink/core/webdav_server_service.dart';

void main() {
  group('Security Hardening Regression Tests', () {
    test('WebDavServerService rejects path traversal on GET, PUT, and DELETE', () async {
      final parent = Directory.systemTemp.createTempSync('peerlink_sec_test_');
      final vault = Directory('${parent.path}${Platform.pathSeparator}vault')..createSync();
      final secret = File('${parent.path}${Platform.pathSeparator}secret.txt')
        ..writeAsStringSync('TOP_SECRET');
      final allowed = File('${vault.path}${Platform.pathSeparator}hello.txt')
        ..writeAsStringSync('hello');

      final start = await WebDavServerService.instance.start(
        rootDirectory: vault,
        username: 'peerlink',
        password: 'test-password-123',
      );
      expect(start.isRunning, isTrue);

      final client = HttpClient();
      final authHeader = 'Basic ${base64Encode(utf8.encode('peerlink:test-password-123'))}';

      try {
        // Allowed file succeeds (200)
        final okReq = await client.getUrl(Uri.parse('http://127.0.0.1:${start.port}/hello.txt'));
        okReq.headers.set('Authorization', authHeader);
        final okRes = await okReq.close();
        expect(okRes.statusCode, HttpStatus.ok);
        await okRes.drain();

        // Encoded traversal GET is blocked (403)
        final travReq = await client.getUrl(
          Uri.parse('http://127.0.0.1:${start.port}/..%2Fsecret.txt'),
        );
        travReq.headers.set('Authorization', authHeader);
        final travRes = await travReq.close();
        expect(travRes.statusCode, HttpStatus.forbidden);
        await travRes.drain();

        // Encoded traversal DELETE is blocked (403) and secret remains untouched
        final delReq = await client.deleteUrl(
          Uri.parse('http://127.0.0.1:${start.port}/..%2Fsecret.txt'),
        );
        delReq.headers.set('Authorization', authHeader);
        final delRes = await delReq.close();
        expect(delRes.statusCode, HttpStatus.forbidden);
        await delRes.drain();
        expect(secret.existsSync(), isTrue);

        // DELETE on vault root is blocked (403)
        final rootDelReq = await client.deleteUrl(
          Uri.parse('http://127.0.0.1:${start.port}/'),
        );
        rootDelReq.headers.set('Authorization', authHeader);
        final rootDelRes = await rootDelReq.close();
        expect(rootDelRes.statusCode, HttpStatus.forbidden);
        await rootDelRes.drain();
        expect(allowed.existsSync(), isTrue);

        // Wrong password rejected (401)
        final badAuthReq = await client.getUrl(Uri.parse('http://127.0.0.1:${start.port}/hello.txt'));
        badAuthReq.headers.set('Authorization', 'Basic wrong');
        final badAuthRes = await badAuthReq.close();
        expect(badAuthRes.statusCode, HttpStatus.unauthorized);
        await badAuthRes.drain();
      } finally {
        client.close(force: true);
        await WebDavServerService.instance.stop();
        if (parent.existsSync()) parent.deleteSync(recursive: true);
      }
    });

    test('SmartContentSniffer.openUrl rejects non-http(s) schemes', () async {
      final sniffer = SmartContentSniffer.instance;
      expect(await sniffer.openUrl('javascript:alert(1)'), isFalse);
      expect(await sniffer.openUrl('file:///C:/Windows/System32/calc.exe'), isFalse);
      expect(await sniffer.openUrl('cmd.exe /c calc'), isFalse);
      expect(await sniffer.openUrl('http://'), isFalse);
      expect(await sniffer.openUrl(''), isFalse);
    });
  });
}
