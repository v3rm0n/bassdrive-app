import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/services/sync/app_sync_service.dart';
import 'package:bassdrive_radio/widgets/sync_settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('generating words shows all three immediately', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.initialize();
    final sync = AppSyncService(storage, relays: []);
    addTearDown(sync.dispose);
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SyncSettingsDialog(service: sync))));
    expect(find.text('Your three sync words'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    await tester.tap(find.text('Generate words'));
    await tester.pumpAndSettle();
    expect(sync.phrase?.split(' '), hasLength(3));
    expect(find.text(sync.phrase!), findsOneWidget);
    expect(find.text('Copy words'), findsOneWidget);
  });
}
