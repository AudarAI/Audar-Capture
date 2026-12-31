import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/clipboard/clip_list.dart';
import 'package:audar/core/clipboard/monitor_logic.dart';
import 'package:audar/platform/clipboard_native.dart';
import 'package:audar/platform/screen_capture_native.dart';
import 'package:audar/services/clipboard/clip_store.dart';
import 'package:audar/services/clipboard/clipboard_manager.dart';

import '../support/fake_clipboard.dart';
import '../support/test_home.dart';

void main() {
  late Directory dir;
  var now = DateTime.utc(2026, 10, 23, 12);
  DateTime clock() => now;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-clip-');
    now = DateTime.utc(2026, 10, 23, 12);
  });
  tearDown(() => deleteTempDir(dir));

  group('ClipStore', () {
    ClipMeta add(ClipStore s, String text, {String type = 'text'}) {
      now = now.add(const Duration(seconds: 1));
      final t = ClipContentType.parse(type);
      return s.insert(
        contentType: t,
        textContent: text,
        contentHash: computeContentHash(t, text),
        sourceApp: 'Notes',
      );
    }

    test(
      'orders pinned first, then by last use; touch moves a clip to the front',
      () {
        final s = ClipStore(dir, clock: clock)..load();
        final a = add(s, 'a'), b = add(s, 'b'), c = add(s, 'c');
        expect(s.all().map((x) => x.textContent), ['c', 'b', 'a']);
        now = now.add(const Duration(seconds: 1));
        s.touch(a.id);
        expect(s.all().map((x) => x.textContent), ['a', 'c', 'b']);
        expect(s.get(a.id)!.useCount, 2);
        expect(s.togglePin(b.id), isTrue);
        expect(s.all().map((x) => x.textContent), ['b', 'a', 'c']);
        expect(
          s.findByHash(computeContentHash(ClipContentType.text, 'c'))!.id,
          c.id,
        );
        expect(s.counts(), (total: 3, pinned: 1));
      },
    );

    test('the limit evicts the least recently used unpinned clips only', () {
      final s = ClipStore(dir, clock: clock)..load();
      final first = add(s, 'old pinned');
      s.togglePin(first.id);
      for (var i = 0; i < 5; i++) {
        add(s, 'n$i');
      }
      expect(s.enforceLimit(3), 2);
      expect(s.all().map((x) => x.textContent), [
        'old pinned',
        'n4',
        'n3',
        'n2',
      ]);
      expect(s.clearHistory(), 3);
      expect(s.all().map((x) => x.textContent), ['old pinned']);
      expect(s.clearAll(), 1);
      expect(s.length, 0);
    });

    test('survives a restart: metadata, images and pasteboard flavours', () {
      final s = ClipStore(dir, clock: clock)..load();
      final png = Uint8List.fromList([1, 2, 3]);
      final img = s.insert(
        contentType: ClipContentType.image,
        imagePng: png,
        contentHash: computeContentHash(ClipContentType.image, png),
      );
      final html = s.insert(
        contentType: ClipContentType.html,
        textContent: 'hi',
        contentHash: 'h',
        representations: [
          ClipRepresentation(
            'public.html',
            Uint8List.fromList('<b>hi</b>'.codeUnits),
          ),
          ClipRepresentation(
            'public.utf8-plain-text',
            Uint8List.fromList('hi'.codeUnits),
          ),
        ],
      );
      s.togglePin(html.id);
      s.flush();

      final again = ClipStore(dir, clock: clock)..load();
      expect(again.length, 2);
      expect(again.get(html.id)!.isPinned, isTrue);
      expect(again.imageBytes(img.id), png);
      expect(again.listImage(img.id)!.path, endsWith('${img.id}.png'));
      expect(
        again
            .representations(html.id)
            .map((r) => (r.format, String.fromCharCodes(r.data)))
            .toList(),
        [('public.html', '<b>hi</b>'), ('public.utf8-plain-text', 'hi')],
      );
      final next = again.insert(
        contentType: ClipContentType.text,
        textContent: 'n',
        contentHash: 'n',
      );
      expect(next.id, greaterThan(html.id));
      again.delete(img.id);
      expect(again.imageFile(img.id).existsSync(), isFalse);
    });

    test('a damaged index starts an empty history and is kept aside', () {
      File('${dir.path}/clips.json').writeAsStringSync('{nope');
      final s = ClipStore(dir)..load();
      expect(s.length, 0);
      expect(File('${dir.path}/clips.json.bad').existsSync(), isTrue);
    });

    test('a thumbnail replaces the full image in lists once made', () async {
      final s = ClipStore(
        dir,
        thumbnailer: (png, edge) async => Uint8List.fromList([9, edge ~/ 100]),
      )..load();
      final img = s.insert(
        contentType: ClipContentType.image,
        imagePng: Uint8List.fromList([1]),
        contentHash: 'i',
      );
      expect(await s.makeThumbnail(img.id), isTrue);
      expect(s.listImage(img.id)!.readAsBytesSync(), [9, 4]);
    });
  });

  group('ClipboardManager', () {
    late FakeClipboard board;
    late FakeClipboardPanel panel;
    late FakeClipboardSettings settings;
    late FakeScreenCapture capture;
    late FakeFileOpener files;
    void Function()? hotkey;
    final actions = <String, void Function()>{};

    ClipboardManager make({bool enabled = true}) {
      board = FakeClipboard();
      panel = FakeClipboardPanel();
      settings = FakeClipboardSettings()..clipboardEnabled = enabled;
      capture = FakeScreenCapture(board);
      files = FakeFileOpener();
      hotkey = null;
      actions.clear();
      final m = ClipboardManager(
        store: ClipStore(dir, clock: clock),
        source: board,
        panel: panel,
        settings: settings,
        texts: PlainClipboardTexts(),
        capture: capture,
        files: files,
        setHotkeyAction: (id, f) {
          f == null ? actions.remove(id) : actions[id] = f;
          if (id == 'clipboardPanel') hotkey = f;
        },
        hotkeyLabel: () => '⇧⌘V',
        pollInterval: const Duration(hours: 1),
        clock: clock,
      );
      addTearDown(m.dispose);
      return m;
    }

    Future<void> copy(ClipboardManager m, String text, {String? from}) async {
      now = now.add(const Duration(seconds: 1));
      board.copyText(text, from: from);
      await m.pollOnce();
    }

    test('off by default does nothing; turning it on starts recording and the hotkey', () async {
      final m = make(enabled: false);
      board.copyText('ignored');
      await m.pollOnce();
      expect(m.clips, isEmpty);
      expect(hotkey, isNull);
      settings.clipboardEnabled = true;
      expect(m.isRunning, isTrue);
      expect(hotkey, isNotNull);
      // The first poll takes whatever is on the clipboard.
      await m.pollOnce();
      expect(m.clips.single.textContent, 'ignored');
      settings.clipboardEnabled = false;
      expect(hotkey, isNull);
      expect(m.clips, isEmpty);
    });

    test('records copies with their app; a repeated copy moves to the front instead of duplicating', () async {
      final m = make();
      await copy(m, 'one', from: 'Safari');
      await copy(m, 'two', from: 'Notes');
      await copy(m, 'one');
      expect(
        m.clips.map((c) => (c.textContent, c.sourceApp, c.useCount)).toList(),
        [('one', 'Safari', 2), ('two', 'Notes', 1)],
      );
      // Nothing changed since: no new poll result.
      await m.pollOnce();
      expect(m.clips, hasLength(2));
    });

    test('password managers and concealed copies are not recorded', () async {
      final m = make();
      await copy(m, 'secret', from: '1Password 7');
      board.copy('concealed');
      await m.pollOnce();
      board.copy('text', text: 'kept', from: 'Notes');
      await m.pollOnce();
      expect(m.clips.map((c) => c.textContent), ['kept']);
    });

    test('rich text, files and images keep their kind and flavours', () async {
      final m = make();
      board.copy(
        'html',
        html: '<p>a &amp; b</p>',
        formats: [ClipRepresentation('public.html', Uint8List(3))],
      );
      await m.pollOnce();
      board.copy('file_path', files: ['/tmp/a.txt', '/tmp/b.png']);
      await m.pollOnce();
      board.copy('image', png: Uint8List.fromList([137, 80]));
      await m.pollOnce();
      final byType = {for (final c in m.clips) c.contentType: c};
      expect(byType[ClipContentType.html]!.textContent, 'a & b');
      expect(
        m.store.representations(byType[ClipContentType.html]!.id).single.format,
        'public.html',
      );
      expect(clipFilePaths(byType[ClipContentType.filePath]!), [
        '/tmp/a.txt',
        '/tmp/b.png',
      ]);
      expect(m.store.imageBytes(byType[ClipContentType.image]!.id), [137, 80]);
    });

    test('copying back writes the captured flavours, several files as file URLs, and is not re-recorded', () async {
      final m = make();
      board.copy(
        'html',
        html: '<b>x</b>',
        text: 'x',
        formats: [ClipRepresentation('public.html', Uint8List(1))],
      );
      await m.pollOnce();
      board.copy('file_path', files: ['/a', '/b']);
      await m.pollOnce();
      await copy(m, 'plain');
      final html = m.clips.firstWhere(
        (c) => c.contentType == ClipContentType.html,
      );
      final files = m.clips.firstWhere(
        (c) => c.contentType == ClipContentType.filePath,
      );

      now = now.add(const Duration(seconds: 1));
      expect(await m.copyClip(html.id), isTrue);
      expect(board.writes.last, 'formats:public.html');
      await m.pollOnce();
      expect(await m.copyClip(html.id, plain: true), isTrue);
      expect(board.writes.last, 'text:x');
      await m.pollOnce();
      expect(await m.copyClip(files.id), isTrue);
      expect(board.writes.last, 'files:/a,/b');
      await m.pollOnce();
      expect(m.clips, hasLength(3), reason: 'our own writes are skipped');
      expect(
        m.clips.first.id,
        files.id,
        reason: 'copying back moves it to the front',
      );
    });

    test(
      'a user copy that lands in the same poll as our write is still recorded',
      () async {
        final m = make();
        await copy(m, 'a');
        await m.copyClip(m.clips.single.id);
        board.copyText('typed right after');
        await m.pollOnce();
        expect(m.clips.first.textContent, 'typed right after');
      },
    );

    test(
      'a failed write leaves no token behind to eat the next copy',
      () async {
        final m = make();
        await copy(m, 'a');
        board.failWrites = true;
        expect(await m.copyClip(m.clips.single.id), isFalse);
        board.failWrites = false;
        await copy(m, 'b');
        expect(m.clips.first.textContent, 'b');
      },
    );

    test('dictation pasting through the clipboard is not recorded', () async {
      final m = make();
      await copy(m, 'before');
      await m.withoutRecording(() async {
        board.copyText('dictated text');
        await m.pollOnce();
        board.copyText('before');
      });
      await m.pollOnce();
      expect(m.clips.map((c) => (c.textContent, c.useCount)).toList(), [
        ('before', 1),
      ]);
      await copy(m, 'after');
      expect(m.clips.first.textContent, 'after');
    });

    test(
      'the history size is enforced on every copy and when lowered',
      () async {
        final m = make();
        settings.clipboardMaxClips = 10;
        for (var i = 0; i < 12; i++) {
          await copy(m, 'c$i');
        }
        expect(m.clips, hasLength(10));
        expect(m.clips.last.textContent, 'c2');
        m.togglePin(m.clips.last.id);
        expect(m.evictionCount(5), 4);
        settings.clipboardMaxClips = 5;
        expect(m.clips, hasLength(6), reason: 'the pinned clip does not count');
      },
    );

    group('captures', () {
      test('their hotkeys come and go with the manager', () {
        final m = make(enabled: false);
        expect(actions, isEmpty);
        settings.clipboardEnabled = true;
        expect(actions.keys, {
          'clipboardPanel',
          'clipboardScreenshot',
          'clipboardScrollCapture',
          'clipboardScreenRecording',
        });
        settings.clipboardEnabled = false;
        expect(actions, isEmpty);
        expect(m.isRunning, isFalse);
      });

      test(
        'a capture is recorded at once and the panel shows it briefly',
        () async {
          final m = make();
          await copy(m, 'before');
          actions['clipboardScreenshot']!();
          await pumpEventQueue();
          expect(capture.calls.single.$1, 'screenshot');
          expect(m.clips.first.contentType, ClipContentType.image);
          expect(panel.calls, ['show']);
          expect(panel.lastFocus, isFalse);
          expect(panel.state.clips.first.type, 'image');
        },
      );

      test('scroll capture and recording get their overlay texts', () async {
        final m = make();
        expect(await m.scrollCapture(), CaptureStatus.done);
        expect(await m.toggleRecording(), CaptureStatus.done);
        expect(capture.calls.map((c) => c.$2), [
          {'done': 'Done'},
          {'stop': 'Stop'},
        ]);
        expect(m.clips, hasLength(2));
      });

      test(
        'a cancelled or refused capture records nothing and shows no panel',
        () async {
          final m = make();
          for (final s in [
            CaptureStatus.cancelled,
            CaptureStatus.permission,
            CaptureStatus.finishing,
          ]) {
            capture.status = s;
            expect(await m.screenshot(), s);
          }
          expect(m.clips, isEmpty);
          expect(panel.calls, isEmpty);
        },
      );

      test('an open panel hides first so it is not in the shot', () async {
        final m = make();
        await m.showPanel();
        await m.screenshot();
        expect(panel.calls, ['show', 'hide', 'show']);
      });

      test('nothing happens while the manager is off', () async {
        final m = make(enabled: false);
        expect(await m.screenshot(), CaptureStatus.unsupported);
        expect(capture.calls, isEmpty);
      });
    });

    group('panel', () {
      test('the hotkey toggles it; search and filters narrow the cards; hiding resets them', () async {
        final m = make();
        await copy(m, 'apple pie');
        await copy(m, '{"json": true}');
        board.copy('image', png: Uint8List.fromList([1]));
        await m.pollOnce();

        hotkey!();
        await pumpEventQueue();
        expect(panel.calls, ['show']);
        expect(panel.state.clips.map((c) => c.type), ['image', 'json', 'text']);
        expect(panel.state.clips.first.imagePath, isNotNull);
        expect(panel.state.texts['openHint'], 'press ⇧⌘V');
        expect(panel.state.canClear, isTrue);

        panel.emit(const PanelQuery('APPLE'));
        expect(panel.state.clips.map((c) => c.text), ['apple pie']);
        expect(panel.state.canClear, isFalse);
        panel.emit(const PanelQuery(''));
        panel.emit(const PanelFilter('image'));
        expect(panel.state.clips.map((c) => c.type), ['image']);
        expect(panel.state.footer, '1 clips');

        hotkey!();
        await pumpEventQueue();
        expect(panel.calls.last, 'hide');
        hotkey!();
        await pumpEventQueue();
        expect(
          panel.state.filter,
          isNull,
          reason: 'a new session starts unfiltered',
        );
      });

      test(
        'pasting writes the clip, then pastes into the app it opened over',
        () async {
          final m = make();
          await copy(m, 'first');
          await copy(m, 'second');
          await m.showPanel();
          final first = m.clips.last;
          now = now.add(const Duration(seconds: 1));
          panel.emit(PanelClipAction('paste', first.id));
          await pumpEventQueue();
          expect(board.writes.last, 'text:first');
          expect(panel.calls.last, 'pasteToTarget');
          expect(m.clips.first.id, first.id);
          await m.pollOnce();
          expect(m.clips, hasLength(2));
        },
      );

      test('a failed write keeps the panel up and says so', () async {
        final m = make();
        await copy(m, 'x');
        await m.showPanel();
        board.failWrites = true;
        expect(await m.pasteClip(m.clips.single.id), isFalse);
        expect(panel.toasts, ['Paste failed']);
        expect(panel.calls, isNot(contains('pasteToTarget')));
        // An image has no text to paste plainly.
        board.failWrites = false;
        board.copy('image', png: Uint8List.fromList([1]));
        await m.pollOnce();
        expect(await m.pasteClip(m.clips.first.id, plain: true), isFalse);
      });

      test('pin, delete, copy, clear and open app from the panel', () async {
        final m = make();
        var opened = 0;
        m.openRequests.listen((_) => opened++);
        await copy(m, 'a');
        await copy(m, 'b');
        await copy(m, 'c');
        await m.showPanel();
        final ids = m.clips.map((c) => c.id).toList();
        panel.emit(PanelClipAction('pin', ids.last));
        expect(panel.state.clips.first.pinned, isTrue);
        panel.emit(PanelClipAction('delete', ids.first));
        expect(m.clips, hasLength(2));
        panel.emit(PanelClipAction('copy', ids[1]));
        await pumpEventQueue();
        expect(board.writes.last, 'text:b');
        expect(panel.calls.last, 'hide');
        await m.showPanel();
        panel.emit(const PanelSignal('clearHistory'));
        expect(m.clips.map((c) => c.textContent), [
          'a',
        ], reason: 'pinned clips stay');
        panel.emit(const PanelSignal('openApp'));
        await pumpEventQueue();
        expect(opened, 1);
      });

      test('a file clip opens or shows in Finder from the panel; a failure keeps it up', () async {
        final m = make();
        board.copy('file_path', files: ['/tmp/rec.mov']);
        await m.pollOnce();
        await copy(m, 'text');
        final file = m.clips.last.id, text = m.clips.first.id;
        await m.showPanel();
        panel.emit(PanelClipAction('open', file));
        await pumpEventQueue();
        expect(files.calls, ['open:/tmp/rec.mov']);
        expect(panel.calls.last, 'hide');

        await m.showPanel();
        files.ok = false;
        panel.emit(PanelClipAction('reveal', file));
        await pumpEventQueue();
        expect(files.calls.last, 'reveal:/tmp/rec.mov');
        expect(panel.toasts, ['Open failed']);
        expect(panel.calls.last, 'show');

        expect(await m.openClip(text), isFalse, reason: 'not a file clip');
        expect(files.calls, hasLength(2));
      });

      test(
        'with show on copy off (the default), copies never open it',
        () async {
          final m = make();
          expect(settings.clipboardShowOnCopy, isFalse);
          await copy(m, 'one');
          await copy(m, 'two');
          board.copy('image', png: Uint8List.fromList([7]));
          await m.pollOnce();
          expect(m.clips, hasLength(3));
          expect(panel.calls, isEmpty);
        },
      );

      test('show on copy opens it without the keyboard, briefly, for new clips only', () {
        fakeAsync((fa) {
          final m = make();
          settings.clipboardShowOnCopy = true;
          board.copyText('new');
          m.pollOnce();
          fa.flushMicrotasks();
          expect(panel.calls, ['show']);
          expect(panel.lastFocus, isFalse);
          fa.elapse(ClipboardManager.showOnCopyDuration);
          expect(panel.calls.last, 'hide');

          // Hovering keeps it.
          board.copyText('newer');
          m.pollOnce();
          fa.flushMicrotasks();
          panel.emit(const PanelSignal('hover'));
          fa.elapse(const Duration(seconds: 10));
          expect(panel.calls.last, isNot('hide'));
          panel.emit(const PanelSignal('hidden'));

          // A repeated copy only reorders.
          final before = panel.calls.length;
          board.copyText('new');
          m.pollOnce();
          fa.flushMicrotasks();
          expect(panel.calls.length, before);
        });
      });
    });
  });
}
