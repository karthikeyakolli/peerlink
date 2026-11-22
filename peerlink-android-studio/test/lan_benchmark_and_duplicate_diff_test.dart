import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/lan_benchmark_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('lan_diff_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Task 3 — LanBenchmarkService Suite', () {
    test('runs throughput benchmark and produces diagnostic metrics', () async {
      final result = await LanBenchmarkService.instance.runBenchmark(durationMs: 500);

      expect(result.throughputMBps > 0, isTrue);
      expect(result.latencyMs >= 0, isTrue);
      expect(result.diagnosticAdvice.isNotEmpty, isTrue);
      expect(result.formattedSpeed.contains('MB/s'), isTrue);
    });
  });
}
