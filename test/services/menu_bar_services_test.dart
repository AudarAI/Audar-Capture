import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/text/word_count.dart';
import 'package:audar/platform/app_tray.dart';
import 'package:audar/platform/float_bar_panel.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/stats/record_stats.dart';

class _Inserter implements TextInserter {
  _Inserter(this.result);
  final InsertResult result;
  final calls = <String>[];
  @override
  Future<InsertResult> insert(String text) async {
    calls.add(text);
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('countWords (ignorePunctuation)', () {
    test('documented examples', () {
      expect(countWords('Hello world'), 2);
      expect(countWords('你好世界'), 4);
      expect(countWords('こんにちは'), 5);
      expect(countWords('안녕하세요'), 5);
      expect(countWords('Straße überall'), 2);
      expect(countWords('Hello 你好 こんにちは Straße مرحبا'), 10);
      expect(countWords('Hello, world!'), 2);
      expect(countWords('你好。世界'), 4);
    });

    test('blank, punctuation-only and mixed tokens', () {
      expect(countWords(''), 0);
      expect(countWords('   \n'), 0);
      expect(countWords('... -- !!'), 0);
      expect(countWords('a-b c_d'), 2);
      expect(countWords('写了3个test'), 5); // 写 了 个 + "3" + "test"
      expect(countWords('😀 ok'), 1);
    });
  });

  test(
    'timeSavedMinutes: typing at 40 wpm minus speaking time, half-up, ≥ 0',
    () {
      expect(timeSavedMinutes(totalWords: 0, totalDurationSec: 0), 0);
      expect(timeSavedMinutes(totalWords: 400, totalDurationSec: 60), 9);
      expect(
        timeSavedMinutes(totalWords: 100, totalDurationSec: 0),
        3,
      ); // 2.5 rounds up
      expect(timeSavedMinutes(totalWords: 10, totalDurationSec: 600), 0);
    },
  );

  test('RecordStats accumulates results and persists them', () {
    final backend = MemoryConfigBackend();
    final results = StreamController<DictationResult>(sync: true);
    final store = UserConfigStore(backend);
    final stats = RecordStats(store, results.stream);
    var changes = 0;
    stats.addListener(() => changes++);
    results.add((text: 'hello brave new world', durationMs: 1500));
    results.add((text: '你好世界', durationMs: 2500));
    results.add((text: '', durationMs: 900)); // ignored
    results.add((text: 'x', durationMs: 0)); // ignored
    expect(stats.totalWords, 8);
    expect(stats.totalDurationSec, 4);
    expect(stats.sessionCount, 2);
    expect(changes, 2);
    store.flush();
    final reloaded = RecordStats(
      UserConfigStore(backend),
      const Stream.empty(),
    );
    expect(reloaded.totalWords, 8);
    expect(reloaded.totalDurationSec, 4);
    stats.dispose();
    reloaded.dispose();
  });

  group('FallbackInserter', () {
    test('keeps a successful native paste', () async {
      final native = _Inserter(const InsertResult.ok());
      final clip = _Inserter(const InsertResult.failed(-2));
      expect(
        (await FallbackInserter(native, clip).insert('hi')).success,
        isTrue,
      );
      expect(clip.calls, isEmpty);
    });

    test('falls back to the clipboard when the paste fails', () async {
      final native = _Inserter(
        const InsertResult.failed(-2, 'Audar is frontmost'),
      );
      final clip = _Inserter(
        const InsertResult.failed(-2, 'copied to clipboard'),
      );
      final r = await FallbackInserter(native, clip).insert('hi');
      expect(r.reason, 'copied to clipboard');
      expect(clip.calls, ['hi']);
    });
  });

  group('NativeBridge insertText', () {
    const channel = MethodChannel('audar/native');
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('maps acks and errors', () async {
      final replies = <Object?>[
        {'success': true},
        {
          'success': false,
          'data': {
            'errorCode': -1,
            'reason': 'Accessibility permission not granted',
          },
        },
      ];
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (replies.isEmpty) {
          throw PlatformException(code: 'boom', message: 'bad');
        }
        return replies.removeAt(0);
      });
      final bridge = NativeBridge(channel: channel);
      expect((await bridge.insert('a')).success, isTrue);
      final denied = await bridge.insert('b');
      expect(
        (denied.success, denied.errorCode, denied.reason),
        (false, -1, 'Accessibility permission not granted'),
      );
      expect((await bridge.insert('c')).reason, 'bad');
      expect(calls.first.arguments, {'text': 'a'});
    });
  });

  group('NativeAppTray', () {
    const channel = MethodChannel('audar/tray');
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> fromNative(String method, [Object? args]) =>
        messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, args),
          ),
          (_) {},
        );

    test('decodes native events and sends options', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      final tray = NativeAppTray(channel: channel);
      final mics = <TrayMicrophone>[];
      var hidden = 0, settings = 0;
      tray.microphoneSelections.listen(mics.add);
      tray.hiddenToTray.listen((_) => hidden++);
      tray.settingsRequests.listen((_) => settings++);
      await fromNative('selectMicrophone', {'id': 'm1', 'label': 'Mic'});
      await fromNative('hiddenToTray');
      await fromNative('openSettings');
      await pumpEventQueue();
      expect(mics, [(id: 'm1', label: 'Mic')]);
      expect((hidden, settings), (1, 1));
      await tray.setAutoHideDockIcon(false);
      await tray.showHint(
        const TrayHint(
          title: 't',
          description: 'd',
          settingsHint: 's',
          openSettings: 'o',
          dismiss: 'x',
        ),
      );
      expect(calls.map((c) => c.method), ['setOptions', 'showHint']);
      expect(calls.first.arguments, {'autoHideDockIcon': false});
    });
  });

  test(
    'NativeFloatBarPanel sends updates and survives a missing plugin',
    () async {
      const channel = MethodChannel('audar/floatbar');
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      final panel = NativeFloatBarPanel(channel: channel);
      await panel.update(
        phase: 'recording',
        label: 'Listening',
        text: 'hello',
        level: 0.5,
      );
      await panel.hide();
      expect(calls.map((c) => c.method), ['update', 'hide']);
      expect(calls.first.arguments, {
        'phase': 'recording',
        'label': 'Listening',
        'text': 'hello',
        'level': 0.5,
      });
      messenger.setMockMethodCallHandler(channel, null);
      await NativeFloatBarPanel(
        channel: const MethodChannel('audar/floatbar/none'),
      ).hide();
    },
  );
}
