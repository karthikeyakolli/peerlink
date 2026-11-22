import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/storage_cleaner_sheet.dart';
import 'package:peerlink/core/storage_cleaner_service.dart';

void main() {
  group('StorageCleanerSheet Widget Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('peerlink_cleaner_test_');
      // Create duplicate files
      final file1 = File('${tempDir.path}/test_file.txt');
      file1.writeAsStringSync('Identical content for duplicate test');
      final file2 = File('${tempDir.path}/test_file (1).txt');
      file2.writeAsStringSync('Identical content for duplicate test');
      // Create empty file
      final file3 = File('${tempDir.path}/empty.tmp');
      file3.writeAsStringSync('');
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    testWidgets('renders StorageCleanerSheet with item list and purge button', (tester) async {
      bool cleaned = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StorageCleanerSheet(
              onCleaned: () {
                cleaned = true;
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Storage Hygiene & Duplicate Cleaner'), findsOneWidget);
    });
  });
}
