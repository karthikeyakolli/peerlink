import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/transfer/transfer_receive_policy_service.dart';

void main() {
  final svc = TransferReceivePolicyService.instance;

  setUp(() {
    svc.resetForTesting();
  });

  group('TransferReceivePolicyService', () {
    test('conflict policies keepBoth, skip, and replace work accurately', () {
      final dir = Directory.systemTemp.createTempSync('peerlink_pol_');
      try {
        File('${dir.path}${Platform.pathSeparator}photo.jpg').writeAsStringSync('orig');

        svc.setConflictPolicy(FileConflictPolicy.keepBoth);
        final keepBoth = svc.resolveTargetFile(dir, 'photo.jpg');
        expect(keepBoth, isNotNull);
        expect(keepBoth!.path.endsWith('photo (1).jpg'), isTrue);

        svc.setConflictPolicy(FileConflictPolicy.skip);
        expect(svc.resolveTargetFile(dir, 'photo.jpg'), isNull);

        svc.setConflictPolicy(FileConflictPolicy.replace);
        final replace = svc.resolveTargetFile(dir, 'photo.jpg');
        expect(replace, isNotNull);
        expect(replace!.path.endsWith('photo.jpg'), isTrue);
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('category sorting maps common file extensions cleanly', () {
      expect(svc.resolveCategorySubfolder('pic.jpg'), '');
      svc.setSortByFileType(true);
      expect(svc.resolveCategorySubfolder('pic.jpg'), 'Photos');
      expect(svc.resolveCategorySubfolder('clip.mp4'), 'Videos');
      expect(svc.resolveCategorySubfolder('song.flac'), 'Audio');
      expect(svc.resolveCategorySubfolder('notes.pdf'), 'Documents');
      expect(svc.resolveCategorySubfolder('data.bin'), 'Other');
    });

    test('blocked peer overrides auto-accept and pinned status', () {
      svc.setAutoAcceptTrusted(true);
      svc.togglePinnedPeer('peer-a');
      expect(svc.isPinned('peer-a'), isTrue);
      expect(svc.shouldAutoAccept(peerId: 'peer-a', isTrusted: true), isTrue);
      expect(svc.shouldAutoAccept(peerId: 'peer-b', isTrusted: false), isFalse);

      svc.blockPeer('peer-a');
      expect(svc.isBlocked('peer-a'), isTrue);
      expect(svc.isPinned('peer-a'), isFalse);
      expect(svc.shouldAutoAccept(peerId: 'peer-a', isTrusted: true), isFalse);
    });

    test('storage pre-check enforces required bytes plus safety reserve', () {
      expect(svc.hasSufficientStorage(requiredBytes: 100, freeBytes: 100, safetyReserveBytes: 0), isTrue);
      expect(svc.hasSufficientStorage(requiredBytes: 100, freeBytes: 99, safetyReserveBytes: 0), isFalse);
      expect(svc.hasSufficientStorage(requiredBytes: 100, freeBytes: 150, safetyReserveBytes: 64), isFalse);
      expect(svc.hasSufficientStorage(requiredBytes: 100, freeBytes: 164, safetyReserveBytes: 64), isTrue);
    });

    test('persists and reloads settings from JSON file', () async {
      final dir = Directory.systemTemp.createTempSync('peerlink_pol_save_');
      try {
        final cfg = File('${dir.path}${Platform.pathSeparator}policy.json');
        svc.setConflictPolicy(FileConflictPolicy.skip);
        svc.setSortByFileType(true);
        svc.setAutoAcceptTrusted(true);
        svc.blockPeer('bad-peer');
        svc.togglePinnedPeer('good-peer');
        await svc.saveToFile(cfg);

        svc.resetForTesting();
        await svc.loadFromFile(cfg);
        expect(svc.conflictPolicy, FileConflictPolicy.skip);
        expect(svc.sortByFileType, isTrue);
        expect(svc.autoAcceptTrusted, isTrue);
        expect(svc.isBlocked('bad-peer'), isTrue);
        expect(svc.isPinned('good-peer'), isTrue);
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('TransferErrorTranslator maps raw network errors to actionable advice', () {
      expect(TransferErrorTranslator.toFriendlyMessage('SocketException: Connection refused'), contains('Receive'));
      expect(TransferErrorTranslator.toFriendlyMessage('timed out (10060)'), contains('Firewall'));
      expect(TransferErrorTranslator.toFriendlyMessage('Insufficient disk space'), contains('storage'));
      expect(TransferErrorTranslator.toFriendlyMessage('SHA-256 verification failed'), contains('integrity'));
    });
  });
}
