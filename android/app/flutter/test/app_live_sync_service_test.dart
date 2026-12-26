import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_live_sync_service.dart';
import 'package:peerlink/core/received_files_service.dart';

void main() {
  group('AppLiveSyncService', () {
    test('notifyFilesChanged notifies both filesChanged and ReceivedFilesService.changes', () async {
      final bus = AppLiveSyncService.instance;
      var busFired = 0;
      var vaultFired = 0;

      final sub1 = bus.filesChanged.listen((_) => busFired++);
      final sub2 = ReceivedFilesService.instance.changes.listen((_) => vaultFired++);

      bus.notifyFilesChanged();
      await Future<void>.delayed(Duration.zero);

      expect(busFired, 1);
      expect(vaultFired, 1);

      await sub1.cancel();
      await sub2.cancel();
    });

    test('handleNativeEvent routes transfer and peer events to matching streams', () async {
      final bus = AppLiveSyncService.instance;
      var filesFired = 0;
      var peersFired = 0;

      final filesSub = bus.filesChanged.listen((_) => filesFired++);
      final peersSub = bus.peersChanged.listen((_) => peersFired++);

      bus.handleNativeEvent({'type': 'incomingFileReceived'});
      bus.handleNativeEvent({'type': 'peerDiscovered'});
      bus.handleNativeEvent({'type': 'btPaired'});
      await Future<void>.delayed(Duration.zero);

      expect(filesFired, 1);
      expect(peersFired, 2);

      await filesSub.cancel();
      await peersSub.cancel();
    });

    test('notifyTabSelected emits active tab index', () async {
      final bus = AppLiveSyncService.instance;
      final seen = <int>[];
      final sub = bus.tabSelected.listen(seen.add);

      bus.notifyTabSelected(2);
      bus.notifyTabSelected(5);
      await Future<void>.delayed(Duration.zero);

      expect(seen, [2, 5]);
      await sub.cancel();
    });
  });
}

