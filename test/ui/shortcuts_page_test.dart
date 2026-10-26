import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/core/config/user_config.dart';
import 'package:speakly/core/hotkeys/blacklist.dart';
import 'package:speakly/core/hotkeys/hotkey_config.dart';
import 'package:speakly/l10n/app_localizations.dart';
import 'package:speakly/ui/pages/shortcuts_page.dart';

void main() {
  testWidgets('lists voice and clipboard hotkeys, not selection translation or the merged no-wake mode', (tester) async {
    final hotkeys = HotkeyConfigService(UserConfigStore(MemoryConfigBackend()), platform: HotkeyPlatform.mac);
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: ShortcutsPage(hotkeys: hotkeys)),
    ));
    await tester.pump();
    for (final id in ['dictation', 'clipboardPanel', 'clipboardScreenshot', 'clipboardScrollCapture', 'clipboardScreenRecording']) {
      expect(find.byKey(Key('feature-$id')), findsOneWidget, reason: id);
    }
    expect(find.byKey(const Key('feature-handsFree')), findsOneWidget);
    expect(find.byKey(const Key('feature-handsFreeNoWake')), findsNothing, reason: 'merged into hands-free');
    expect(find.byKey(const Key('feature-selectionTranslatePopup')), findsNothing);
    expect(find.byKey(const Key('feature-selectionTranslateReplace')), findsNothing);
  });
}
