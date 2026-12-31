import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/bluetooth_chat_history_service.dart';

void main() {
  test('BluetoothChatHistoryService saves attachments and respects user retention choice', () async {
    final tmp = await Directory.systemTemp.createTemp('peerlink_bt_hist_test_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    final now = DateTime(2026, 12, 31, 12, 0);
    final svc = BluetoothChatHistoryService.instance;
    svc.configureForTesting(dir: tmp, clock: () => now);

    // Add one 8-day-old message and one recent attachment message
    await svc.appendMessage(SavedChatMessage(
      id: 'old_1',
      peerKey: 'peer_a',
      peerName: 'Phone A',
      text: 'old note',
      isMe: true,
      status: 'SENT',
      timestamp: now.subtract(const Duration(days: 8)),
    ));
    await svc.appendMessage(SavedChatMessage(
      id: 'att_1',
      peerKey: 'peer_a',
      peerName: 'Phone A',
      text: '📎 report.pdf',
      isMe: true,
      status: 'QUEUED',
      timestamp: now.subtract(const Duration(hours: 2)),
      attachmentName: 'report.pdf',
      attachmentSizeBytes: 24576,
      localPath: '${tmp.path}${Platform.pathSeparator}report.pdf',
    ));

    // Default 7-day mode prunes old_1 and preserves att_1 with attachment fields
    final msgs7d = svc.getMessages('peer_a');
    expect(msgs7d.length, 1);
    expect(msgs7d.first.id, 'att_1');
    expect(msgs7d.first.attachmentName, 'report.pdf');
    expect(msgs7d.first.attachmentSizeBytes, 24576);

    await svc.updateMessageAttachment('peer_a', 'att_1', status: 'SENT');
    expect(svc.getMessages('peer_a').first.status, 'SENT');

    // Reload from disk with user choice "untilCleared"
    await svc.setRetentionMode(ChatRetentionMode.untilCleared);
    await svc.appendMessage(SavedChatMessage(
      id: 'old_keep',
      peerKey: 'peer_a',
      peerName: 'Phone A',
      text: 'keep forever',
      isMe: false,
      status: 'DELIVERED',
      timestamp: now.subtract(const Duration(days: 15)),
    ));
    expect(svc.messageCountForPeer('peer_a'), 2);
  });
}
