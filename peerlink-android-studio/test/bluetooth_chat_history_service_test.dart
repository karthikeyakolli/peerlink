import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/bluetooth_chat_history_service.dart';

void main() {
  test('saves BT chat locally, prunes >7 days in sevenDays mode, keeps all in untilCleared mode', () async {
    final tmp = Directory.systemTemp.createTempSync('peerlink_bt_hist_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final now = DateTime(2026, 12, 26, 10, 0);
    final svc = BluetoothChatHistoryService.instance;
    svc.configureForTesting(dir: tmp, clock: () => now);
    await svc.ensureLoaded();

    // Add 10-day-old message and recent message
    await svc.appendMessage(SavedChatMessage(
      id: 'old-1',
      peerKey: 'moto g max',
      peerName: 'moto g max',
      text: 'Old message',
      isMe: true,
      status: 'SENT',
      timestamp: now.subtract(const Duration(days: 10)),
    ));
    await svc.appendMessage(SavedChatMessage(
      id: 'new-1',
      peerKey: 'moto g max',
      peerName: 'moto g max',
      text: 'Recent message',
      isMe: false,
      status: 'Received',
      timestamp: now.subtract(const Duration(days: 2)),
    ));

    // In default 7-day mode, old message is automatically pruned
    final msgs7d = svc.getMessages('moto g max');
    expect(msgs7d.length, 1);
    expect(msgs7d.first.text, 'Recent message');

    // Switch to keep until cleared -> old messages stay
    await svc.setRetentionMode(ChatRetentionMode.untilCleared);
    await svc.appendMessage(SavedChatMessage(
      id: 'old-2',
      peerKey: 'moto g max',
      peerName: 'moto g max',
      text: 'Kept old message',
      isMe: true,
      status: 'SENT',
      timestamp: now.subtract(const Duration(days: 30)),
    ));
    expect(svc.getMessages('moto g max').length, 2);

    // Reload from disk verifies persistence
    svc.configureForTesting(dir: tmp, clock: () => now);
    await svc.ensureLoaded();
    expect(svc.retentionMode, ChatRetentionMode.untilCleared);
    expect(svc.getMessages('moto g max').length, 2);

    // Manual clear works
    await svc.clearConversation('moto g max');
    expect(svc.getMessages('moto g max'), isEmpty);
  });
}
