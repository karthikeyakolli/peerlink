import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/features/settings/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const desktopChannel = MethodChannel('org.peerlink/desktop_shell');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'getHardwareState') {
        return {
          'permissions': {
            'storage': true,
            'nearbyDevices': true,
            'localNetwork': true,
            'bluetooth': false,
            'camera': true,
            'microphone': true,
            'notifications': true,
          },
          'hardware': {
            'wifiEnabled': true,
            'lanEnabled': true,
            'usbEnabled': false,
            'hotspotEnabled': false,
            'bluetoothEnabled': false,
          },
        };
      }
      if (call.method == 'openSettingsPage') return true;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(desktopChannel, null);
  });

  Future<void> scrollDownAndBackUp(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -1200));
    await tester.pumpAndSettle();
    await tester.drag(scrollable, const Offset(0, 1200));
    await tester.pumpAndSettle();
  }

  void expectNoDuplicateSwitchLabels(WidgetTester tester) {
    final tiles = tester.widgetList<SwitchListTile>(find.byType(SwitchListTile));
    final seen = <String>{};
    for (final tile in tiles) {
      final titleWidget = tile.title;
      if (titleWidget is Text && titleWidget.data != null) {
        final label = titleWidget.data!.trim();
        expect(
          seen.add(label),
          isTrue,
          reason: 'Duplicate SwitchListTile label found: "$label"',
        );
      }
    }
  }

  testWidgets('SettingsScreen reopens twice cleanly without ErrorWidget or duplicate switch labels', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open_settings_button'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
                child: const Text('Open Settings'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1st open
    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
    expectNoDuplicateSwitchLabels(tester);
    await scrollDownAndBackUp(tester);
    expect(find.byType(ErrorWidget), findsNothing);

    // Pop back to Home
    final NavigatorState navigator = tester.state(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open_settings_button')), findsOneWidget);

    // 2nd open
    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
    expectNoDuplicateSwitchLabels(tester);
    await scrollDownAndBackUp(tester);
    expect(find.byType(ErrorWidget), findsNothing);
  });
}
