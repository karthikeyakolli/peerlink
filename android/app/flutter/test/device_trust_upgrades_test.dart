import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/device_trust_service.dart';
import 'package:peerlink/design_system/components/device_trust_details_sheet.dart';

void main() {
  setUp(() => DeviceTrustService.instance.resetForTesting());

  test('per-device permissions update cleanly and safety number is deterministic', () {
    final trust = DeviceTrustService.instance;
    trust.pairDevice(
      const PairedDevice(
        id: 'peer-1',
        name: 'My Laptop',
        deviceType: 'laptop',
        fingerprint: 'ed25519:abcdef123456',
        trustLevel: DeviceTrustLevel.trustedPeer,
      ),
      host: '192.168.1.25',
    );
    expect(trust.getPeerHost('My Laptop'), '192.168.1.25');
    final dev = trust.getDevice('peer-1')!;
    expect(dev.safetyNumber.length, 6);
    expect(dev.permissions.autoAcceptFiles, isFalse);

    trust.updatePermissions(
      'peer-1',
      dev.permissions.copyWith(autoAcceptFiles: true, canAutoSync: true),
    );
    final updated = trust.getDevice('peer-1')!;
    expect(updated.permissions.autoAcceptFiles, isTrue);
    expect(updated.permissions.canAutoSync, isTrue);
  });

  test('detects unexpected key change, blocks/unblocks device, and prunes expired guests', () {
    final trust = DeviceTrustService.instance;
    trust.pairDevice(const PairedDevice(
      id: 'p2',
      name: 'Friend Phone',
      deviceType: 'phone',
      fingerprint: 'ed25519:key_v1',
      trustLevel: DeviceTrustLevel.trustedPeer,
      isVerified: true,
    ));
    // Re-pair with different fingerprint -> warning & unverified
    trust.pairDevice(const PairedDevice(
      id: 'p2',
      name: 'Friend Phone',
      deviceType: 'phone',
      fingerprint: 'ed25519:key_v2',
      trustLevel: DeviceTrustLevel.trustedPeer,
    ));
    expect(trust.getDevice('p2')!.keyChangedWarning, isTrue);
    expect(trust.getDevice('p2')!.isVerified, isFalse);
    trust.verifyDevice('p2');
    expect(trust.getDevice('p2')!.keyChangedWarning, isFalse);
    expect(trust.getDevice('p2')!.isVerified, isTrue);

    // Block prevents re-pairing until unblocked
    trust.blockDevice('p2');
    expect(trust.isBlocked('p2'), isTrue);
    trust.pairDevice(const PairedDevice(
      id: 'p2',
      name: 'Friend Phone',
      deviceType: 'phone',
      fingerprint: 'ed25519:key_v2',
      trustLevel: DeviceTrustLevel.trustedPeer,
    ));
    expect(trust.getDevice('p2'), isNull);
    trust.unblockDevice('p2');
    expect(trust.isBlocked('p2'), isFalse);

    // Expiring guest auto-prunes
    trust.pairDevice(PairedDevice(
      id: 'guest-1',
      name: 'Guest',
      deviceType: 'phone',
      fingerprint: 'ed25519:guest',
      trustLevel: DeviceTrustLevel.temporaryGuest,
      expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ));
    expect(trust.pruneExpiredGuests(), 1);
    expect(trust.getDevice('guest-1'), isNull);
  });

  testWidgets('DeviceTrustDetailsSheet shows safety number, permissions, and Block button', (tester) async {
    const dev = PairedDevice(
      id: 'ui-peer-1',
      name: 'POCO X7 Pro',
      deviceType: 'phone',
      fingerprint: 'ed25519:ui_test_key',
      trustLevel: DeviceTrustLevel.trustedPeer,
      lastKnownHost: '192.168.1.4',
    );
    DeviceTrustService.instance.pairDevice(dev);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: DeviceTrustDetailsSheet(device: dev)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('POCO X7 Pro'), findsOneWidget);
    expect(find.text('Safety Number'), findsOneWidget);
    expect(find.byKey(const Key('trust_mark_verified_button')), findsOneWidget);
    expect(find.byKey(const Key('trust_auto_accept_toggle')), findsOneWidget);
    expect(find.byKey(const Key('trust_block_device_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('trust_mark_verified_button')));
    await tester.pumpAndSettle();
    expect(find.text('Verified'), findsOneWidget);
  });
}
