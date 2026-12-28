import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/peer_room_service.dart';

void main() {
  test('PeerRoom LAN video streaming serves 200, 206 Range, watch HTML, sync state, and 404 after stop', () async {
    final tmpDir = await Directory.systemTemp.createTemp('peerroom_stream_test_');
    final videoFile = File('${tmpDir.path}${Platform.pathSeparator}sample.mp4');
    final bytes = List<int>.generate(2048, (i) => i % 251);
    await videoFile.writeAsBytes(bytes);

    final service = PeerRoomService.instance;
    final room = service.createRoom(roomName: 'Movie Night', hostDeviceId: 'host-1');
    try {
      final stream = await service.shareVideoStream(
        pin: room.pin,
        filePath: videoFile.path,
        hostName: 'POCO X7 Pro',
      );
      expect(stream, isNotNull);
      expect(stream!.fileName, 'sample.mp4');
      expect(stream.mimeType, 'video/mp4');
      expect(stream.fileSizeBytes, 2048);

      final client = HttpClient();
      final streamUrl = Uri.parse(service.getStreamPlaybackUrl(room.pin)!);
      final watchUrl = Uri.parse(service.getWatchPageUrl(room.pin)!);

      // 1. Full GET -> 200 OK with exact bytes
      final fullReq = await client.getUrl(streamUrl);
      final fullResp = await fullReq.close();
      expect(fullResp.statusCode, HttpStatus.ok);
      expect(fullResp.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
      final fullBody = await fullResp.fold<List<int>>([], (a, b) => a..addAll(b));
      expect(fullBody, bytes);

      // 2. Range GET -> 206 Partial Content with exact slice bytes 100..299
      final rangeReq = await client.getUrl(streamUrl);
      rangeReq.headers.set(HttpHeaders.rangeHeader, 'bytes=100-299');
      final rangeResp = await rangeReq.close();
      expect(rangeResp.statusCode, HttpStatus.partialContent);
      expect(rangeResp.headers.value(HttpHeaders.contentRangeHeader), 'bytes 100-299/2048');
      final rangeBody = await rangeResp.fold<List<int>>([], (a, b) => a..addAll(b));
      expect(rangeBody, bytes.sublist(100, 300));

      // 3. Invalid streamId -> 404 Not Found (failure path)
      final badUrl = streamUrl.replace(path: '/room/${room.pin}/stream/nonexistent');
      final badReq = await client.getUrl(badUrl);
      final badResp = await badReq.close();
      expect(badResp.statusCode, HttpStatus.notFound);
      await badResp.drain();

      // 3b. Missing/invalid stream token -> 403 Forbidden (security path)
      final unauthUrl = streamUrl.replace(queryParameters: {'token': 'wrong'});
      final unauthReq = await client.getUrl(unauthUrl);
      final unauthResp = await unauthReq.close();
      expect(unauthResp.statusCode, HttpStatus.forbidden);
      await unauthResp.drain();

      // 4. Watch HTML page -> 200 with <video> tag
      final watchReq = await client.getUrl(watchUrl);
      final watchResp = await watchReq.close();
      expect(watchResp.statusCode, HttpStatus.ok);
      final html = await watchResp.transform(utf8.decoder).join();
      expect(html, contains('<video'));
      expect(html, contains('sample.mp4'));

      // 4b. Attach subtitle (.srt) -> served at /room/<pin>/subtitles and linked in /watch HTML
      final srtFile = File('${tmpDir.path}${Platform.pathSeparator}sample.srt');
      await srtFile.writeAsString('1\n00:00:00,000 --> 00:00:02,000\nHello Watch Party\n');
      final subOk = await service.shareSubtitle(pin: room.pin, filePath: srtFile.path);
      expect(subOk, isTrue);
      final subUrl = Uri.parse(service.getSubtitleUrl(room.pin)!);
      final subReq = await client.getUrl(subUrl);
      final subResp = await subReq.close();
      expect(subResp.statusCode, HttpStatus.ok);
      final subBody = await subResp.transform(utf8.decoder).join();
      expect(subBody, contains('Hello Watch Party'));
      final watchSubReq = await client.getUrl(watchUrl);
      final watchSubResp = await watchSubReq.close();
      final watchSubHtml = await watchSubResp.transform(utf8.decoder).join();
      expect(watchSubHtml, contains('<track kind="subtitles"'));

      // 5. Playback sync state via HTTP POST
      final syncUrl = streamUrl.replace(path: '/room/${room.pin}/stream/state');
      final syncReq = await client.postUrl(syncUrl);
      syncReq.headers.contentType = ContentType.json;
      syncReq.write(jsonEncode({'isPlaying': false, 'positionMs': 42000}));
      final syncResp = await syncReq.close();
      expect(syncResp.statusCode, HttpStatus.ok);
      await syncResp.drain();
      expect(service.getRoom(room.pin)?.activeStream?.isPlaying, isFalse);
      expect(service.getRoom(room.pin)?.activeStream?.positionMs, 42000);

      // 6. Stop stream -> 404 on subsequent stream request
      service.stopVideoStream(pin: room.pin);
      expect(service.getRoom(room.pin)?.activeStream, isNull);
      final stoppedReq = await client.getUrl(streamUrl);
      final stoppedResp = await stoppedReq.close();
      expect(stoppedResp.statusCode, HttpStatus.notFound);
      await stoppedResp.drain();

      client.close();
    } finally {
      service.closeRoom(room.pin);
      await tmpDir.delete(recursive: true);
    }
  });
}
