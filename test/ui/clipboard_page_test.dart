import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/clipboard_native.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_clipboard.dart';
import '../support/test_home.dart';

void main() {
  late Directory dir;
  late FakeClipboard board;
  late FakeClipboardPanel panel;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-clip-ui-');
    board = FakeClipboard();
    panel = FakeClipboardPanel();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    bool enabled = false,
    Size size = const Size(1400, 1000),
    FakeFileOpener? files,
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      edge: home.edge(),
      backend: MemoryConfigBackend({
        ...signedInAudarConfig(),
        if (enabled) 'clipboardManager': {'enabled': 'true'},
      }),
      audarHttp: signedInAudarHttp().request,
      audarConnector: FakeAudarServer().connect,
      clipboardSource: board,
      clipboardPanel: panel,
      clipboardDir: dir,
      fileOpener: files,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_US',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    // Stops the poll timer and writes the index (AppServices.dispose does
    // not complete under fake time).
    s.clipboard.dispose();
    s.settings.store.flush();
    await tester.pump(const Duration(seconds: 2));
  }

  /// One monitor poll.
  Future<void> poll(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  testWidgets(
    'off until turned on; then copies show up, newest first, grouped',
    (tester) async {
      final s = await pumpApp(tester);
      await tester.tap(find.text('Clipboard'));
      await tester.pump();
      expect(find.text('Clipboard manager is off'), findsOneWidget);
      board.copyText('ignored while off');
      await poll(tester);

      await tester.tap(find.byKey(const Key('cb-enable')));
      await tester.pump();
      expect(s.settings.clipboardEnabled, isTrue);
      await poll(tester);
      expect(
        find.text('ignored while off'),
        findsWidgets,
        reason: 'the clipboard at start is recorded',
      );

      board.copyText('https://example.com/a', from: 'Safari');
      await poll(tester);
      board.copy('image', png: Uint8List.fromList([1, 2, 3]), from: 'Preview');
      await poll(tester);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.byKey(const Key('cb-footer-count')), findsOneWidget);
      expect(find.text('3 items'), findsOneWidget);
      // The newest is selected.
      expect(find.byKey(const Key('cb-detail-image')), findsOneWidget);
      expect(find.byKey(const Key('cb-open-panel')), findsOneWidget);
      await finish(tester, s);
    },
  );

  testWidgets('select, copy, pin, delete, search, filter and clear', (
    tester,
  ) async {
    final s = await pumpApp(tester, enabled: true);
    await tester.tap(find.text('Clipboard'));
    await tester.pump();
    expect(find.byKey(const Key('cb-empty')), findsOneWidget);
    for (final t in ['alpha', 'beta', 'gamma']) {
      board.copyText(t);
      await poll(tester);
      await tester.pump(const Duration(seconds: 1));
    }
    final ids = s.clipboard.clips.map((c) => c.id).toList();

    await tester.tap(find.byKey(Key('cb-row-${ids[2]}')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('cb-detail-text')),
        matching: find.text('alpha'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('cb-copy')));
    await tester.pump();
    expect(board.writes.last, 'text:alpha');
    expect(find.text('Copied'), findsOneWidget);
    await poll(tester);
    expect(
      s.clipboard.clips.first.textContent,
      'alpha',
      reason: 'copying moves it to the front',
    );
    expect(
      s.clipboard.clips,
      hasLength(3),
      reason: 'our own write is not recorded',
    );

    await tester.tap(find.byKey(const Key('cb-pin')));
    await tester.pump();
    expect(find.text('PINNED'), findsOneWidget);
    expect(find.text('Unpin'), findsOneWidget);
    expect(find.text('3 items · 1 pinned'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cb-search')), 'GAM');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(Key('cb-row-${ids[0]}')), findsOneWidget);
    expect(find.byKey(Key('cb-row-${ids[1]}')), findsNothing);
    expect(
      find.byKey(const Key('cb-clear-history')),
      findsNothing,
      reason: 'only over the full list',
    );
    await tester.enterText(find.byKey(const Key('cb-search')), '');
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('cb-filter-pinned')));
    await tester.pump();
    expect(find.byKey(Key('cb-row-${ids[2]}')), findsOneWidget);
    expect(find.byKey(Key('cb-row-${ids[0]}')), findsNothing);
    await tester.tap(find.byKey(const Key('cb-filter-all')));
    await tester.pump();

    await tester.tap(find.byKey(Key('cb-row-${ids[1]}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cb-delete')));
    await tester.pump();
    expect(s.clipboard.clips.map((c) => c.textContent), ['alpha', 'gamma']);

    await tester.tap(find.byKey(const Key('cb-clear-history')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cb-clear-confirm')));
    await tester.pumpAndSettle();
    expect(s.clipboard.clips.map((c) => c.textContent), [
      'alpha',
    ], reason: 'pinned clips are kept');
    await finish(tester, s);
  });

  testWidgets('the page fits the window at its minimum size', (tester) async {
    // MainFlutterWindow.contentMinSize; at the old 800x600 initial size the
    // detail's actions overflowed.
    final s = await pumpApp(tester, size: const Size(960, 640));
    await tester.tap(find.text('Clipboard'));
    await tester.pump();
    expect(find.text('Clipboard manager is off'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cb-enable')));
    await tester.pump();
    expect(find.byKey(const Key('cb-empty')), findsOneWidget);
    board.copyText('a clip with some text in it', from: 'Safari');
    await poll(tester);
    expect(find.byKey(const Key('cb-detail-text')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('cb-delete')));
    expect(find.byKey(const Key('cb-delete')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const Key('cb-view-grid')));
    await tester.pump();
    expect(
      find.byKey(Key('cb-card-${s.clipboard.clips.single.id}')),
      findsOneWidget,
    );
    await finish(tester, s);
  });

  testWidgets('grid view: cards, hover actions; the choice is saved', (
    tester,
  ) async {
    final s = await pumpApp(tester, enabled: true);
    for (final t in ['alpha', 'beta']) {
      board.copyText(t, from: 'Notes');
      await poll(tester);
      await tester.pump(const Duration(seconds: 1));
    }
    board.copy('image', png: Uint8List.fromList([1, 2, 3]), from: 'Preview');
    await poll(tester);
    final ids = s.clipboard.clips.map((c) => c.id).toList(); // newest first
    await tester.tap(find.text('Clipboard'));
    await tester.pump();
    expect(
      find.byKey(const Key('cb-detail-image')),
      findsOneWidget,
      reason: 'list view by default',
    );

    await tester.tap(find.byKey(const Key('cb-view-grid')));
    await tester.pump();
    expect(s.settings.clipboardGridView, isTrue);
    for (final id in ids) {
      expect(find.byKey(Key('cb-card-$id')), findsOneWidget);
    }
    expect(
      find.byKey(const Key('cb-detail-image')),
      findsNothing,
      reason: 'no detail pane in the grid',
    );
    expect(find.text('beta'), findsOneWidget);

    // Select by tap, then ↓ moves on; ⌘C copies the selection.
    await tester.tap(find.byKey(Key('cb-card-${ids[1]}')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(board.writes.last, 'text:alpha');
    await tester.pump(const Duration(seconds: 3));

    // Copy / Pin / Delete show on hover.
    expect(find.byKey(Key('cb-card-copy-${ids[1]}')), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(
      location: tester.getCenter(find.byKey(Key('cb-card-${ids[1]}'))),
    );
    await tester.pump();
    await tester.tap(find.byKey(Key('cb-card-copy-${ids[1]}')));
    await tester.pump();
    expect(board.writes.last, 'text:beta');
    // Copying moves the clip to the front, out from under the mouse.
    await mouse.moveTo(tester.getCenter(find.byKey(Key('cb-card-${ids[1]}'))));
    await tester.pump();
    await tester.tap(find.byKey(Key('cb-card-pin-${ids[1]}')));
    await tester.pump();
    expect(
      s.clipboard.clips.firstWhere((c) => c.id == ids[1]).isPinned,
      isTrue,
    );
    await mouse.moveTo(tester.getCenter(find.byKey(Key('cb-card-${ids[2]}'))));
    await tester.pump();
    await tester.tap(find.byKey(Key('cb-card-delete-${ids[2]}')));
    await tester.pump();
    expect(s.clipboard.clips.map((c) => c.id), isNot(contains(ids[2])));

    // Narrowed to nothing.
    await tester.enterText(find.byKey(const Key('cb-search')), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No matching clips'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cb-search')), '');
    await tester.pump(const Duration(milliseconds: 300));

    final store = s.settings.store;
    await finish(tester, s);
    expect(store.get('clipboardManager', 'pageView'), 'grid');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'settings: lowering the history size asks first; clear all data',
    (tester) async {
      final s = await pumpApp(tester, enabled: true);
      for (var i = 0; i < 12; i++) {
        board.copyText('clip $i');
        await poll(tester);
      }
      await tester.tap(find.text('Clipboard'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cb-settings')));
      await tester.pumpAndSettle();
      expect(find.text('Ignored Applications'), findsOneWidget);
      expect(find.byKey(const Key('cb-show-on-copy')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('cb-max-clips')), '10');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Reduce history size?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cb-max-confirm')));
      await tester.pumpAndSettle();
      expect(s.settings.clipboardMaxClips, 10);
      expect(s.clipboard.clips, hasLength(10));

      await tester.tap(find.byKey(const Key('cb-clear-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cb-clear-all-confirm')));
      await tester.pumpAndSettle();
      expect(s.clipboard.clips, isEmpty);
      await tester.tap(find.byKey(const Key('cb-settings-done')));
      await tester.pumpAndSettle();
      await finish(tester, s);
    },
  );

  testWidgets('"Open app" on the floating panel shows the Clipboard page', (
    tester,
  ) async {
    final s = await pumpApp(tester, enabled: true);
    expect(find.text('Clipboard manager is off'), findsNothing);
    await s.clipboard.showPanel();
    panel.emit(const PanelSignal('openApp'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('cb-empty')), findsOneWidget);
    expect(panel.calls.last, 'hide');
    await finish(tester, s);
  });

  testWidgets('a file clip (a recording) opens, or shows in Finder', (
    tester,
  ) async {
    final files = FakeFileOpener();
    final s = await pumpApp(tester, enabled: true, files: files);
    await tester.tap(find.text('Clipboard'));
    await tester.pump();
    board.copy('file_path', files: ['/Users/me/Movies/Audar/rec.mov']);
    await poll(tester);
    await tester.tap(find.text('rec.mov').first);
    await tester.pump();

    await tester.tap(find.byKey(const Key('cb-open')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cb-reveal')));
    await tester.pump();
    expect(files.calls, [
      'open:/Users/me/Movies/Audar/rec.mov',
      'reveal:/Users/me/Movies/Audar/rec.mov',
    ]);

    files.ok = false;
    await tester.tap(find.byKey(const Key('cb-open')));
    await tester.pump();
    expect(
      find.text("Couldn't open the file. It may have been moved or deleted."),
      findsOneWidget,
    );
    await finish(tester, s);
  });
}
