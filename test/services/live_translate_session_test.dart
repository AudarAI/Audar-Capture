import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/services/live_translate/live_translate_session.dart';
import 'package:audar/services/live_translate/live_translator.dart';
import 'package:audar/services/live_translate/lt_idle.dart';
import 'package:audar/services/live_translate/lt_models.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/eventually.dart';
import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('LtIdleWatcher', () {
    final t0 = DateTime(2026, 10, 23, 10);
    DateTime at(int s) => t0.add(Duration(seconds: s));

    test(
      'opening silence never reminds; 30 s after the last activity does',
      () {
        final w = LtIdleWatcher()..start();
        expect(
          w.tick(at(120), listening: true, snoozed: false),
          LtIdleAction.none,
        );
        w.activity(at(120));
        expect(
          w.tick(at(149), listening: true, snoozed: false),
          LtIdleAction.none,
        );
        expect(
          w.tick(at(150), listening: true, snoozed: false),
          LtIdleAction.remind,
        );
        expect(w.remaining(at(170)), const Duration(seconds: 40));
        expect(
          w.tick(at(210), listening: true, snoozed: false),
          LtIdleAction.stop,
        );
        expect(w.showing, isFalse);
      },
    );

    test('speech dismisses it; keep translating asks again a minute later', () {
      final w = LtIdleWatcher()..start();
      w.activity(at(0));
      expect(
        w.tick(at(30), listening: true, snoozed: false),
        LtIdleAction.remind,
      );
      w.activity(at(35));
      expect(w.showing, isFalse);
      expect(
        w.tick(at(65), listening: true, snoozed: false),
        LtIdleAction.remind,
      );
      w.keepTranslating(at(70));
      expect(
        w.tick(at(129), listening: true, snoozed: false),
        LtIdleAction.none,
      );
      expect(
        w.tick(at(130), listening: true, snoozed: false),
        LtIdleAction.remind,
      );
    });

    test('pause, a dead connection and snooze keep it quiet; hovering freezes the countdown', () {
      final w = LtIdleWatcher()..start();
      w.activity(at(0));
      w.paused(at(1));
      expect(
        w.tick(at(100), listening: true, snoozed: false),
        LtIdleAction.none,
      );
      w.resumed(at(100));
      expect(
        w.tick(at(129), listening: true, snoozed: false),
        LtIdleAction.none,
      );
      expect(
        w.tick(at(140), listening: false, snoozed: false),
        LtIdleAction.none,
      );
      expect(
        w.tick(at(169), listening: true, snoozed: false),
        LtIdleAction.none,
        reason: 'the clock restarted at reconnect',
      );
      expect(
        w.tick(at(170), listening: true, snoozed: true),
        LtIdleAction.none,
      );
      expect(
        w.tick(at(230), listening: true, snoozed: false),
        LtIdleAction.remind,
      );
      w.hovered(at(240), true);
      expect(
        w.tick(at(400), listening: true, snoozed: false),
        LtIdleAction.none,
      );
      w.hovered(at(400), false);
      expect(w.remaining(at(400)), const Duration(seconds: 50));
    });
  });

  group('LiveTranslateSession', () {
    late Directory dir;
    late FakeAudarServer server;
    late FakeCapture capture;
    late LtHistoryStore history;
    late List<MeetingDraft> notes;
    late LiveTranslateSession session;
    var now = DateTime(2026, 10, 23, 10);

    LiveTranslateSession make({Duration tick = const Duration(seconds: 1)}) {
      final tokens = AudarTokenProvider.apiKey(
        apiBase: Uri.parse('https://api.example.com'),
        apiKey: 'k',
        http: FakeTokenEndpoint().request,
      );
      return LiveTranslateSession(
        capture: capture,
        history: history,
        audioDir: Directory('${dir.path}/audio'),
        translator: (target, elapsedMs) => LiveTranslator(
          tokens: tokens,
          connector: server.connect,
          wsBase: Uri.parse('wss://api.example.com'),
          targetLanguage: target,
          elapsedMs: elapsedMs,
          finishTimeout: const Duration(milliseconds: 200),
        ),
        requestNotes: (d) async {
          notes.add(d);
          return 'mtg_1';
        },
        microphoneId: () => 'mic-2',
        tickEvery: tick,
        clock: () => now,
      );
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('audar-lt-');
      server = FakeAudarServer()
        ..onConnect = ((s) => s.ready())
        ..onText = (s, m) {
          if (m['type'] == 'stop') s.push({'type': 'pipeline_complete'});
        };
      capture = FakeCapture();
      history = LtHistoryStore(Directory('${dir.path}/history'));
      notes = [];
      now = DateTime(2026, 10, 23, 10);
      session = make();
    });

    tearDown(() async {
      session.dispose();
      await deleteTempDir(dir);
    });

    test(
      'translates the mic and saves the session to History on End',
      () async {
        await session.start(targetLanguage: 'en-US');
        await settle();
        expect(session.isActive, isTrue);
        expect(capture.lastDevice, 'mic-2');
        expect(server.last.url.queryParameters['target_lang'], 'en-US');

        capture.feed(1500);
        await settle();
        expect(server.last.audioBytes, 1500 * 32);
        server.last
          ..push({'type': 'stt_segment', 'text': '你好。', 'segment_index': 0})
          ..push({
            'type': 'translation_complete',
            'text': 'Hello.',
            'segment_index': 0,
          });
        await settle();
        expect(session.hasContent, isTrue);

        now = now.add(const Duration(seconds: 75));
        final ended = session.ended.first;
        expect(await session.end(), LtEndResult.saved);
        expect((await ended).recordId, isNotNull);
        expect(session.isActive, isFalse);
        expect(capture.stops, 1);

        final r = history.records.single;
        expect(r.targetLanguage, 'en-US');
        expect(r.durationMs, 75000);
        expect(r.rows.single.text, '你好。');
        expect(r.rows.single.translation, 'Hello.');
        expect(notes, isEmpty);
        expect(
          Directory('${dir.path}/audio').listSync(),
          isEmpty,
          reason: 'the recording is only kept for AI notes',
        );

        // It survives a restart.
        final reloaded = LtHistoryStore(Directory('${dir.path}/history'));
        expect(
          jsonEncode(reloaded.records.single.toJson()),
          jsonEncode(r.toJson()),
        );
      },
    );

    test('a session that heard nothing saves nothing', () async {
      await session.start(targetLanguage: 'en-US');
      await settle();
      capture.feed(500);
      final ended = session.ended.first;
      expect(await session.end(notes: true), LtEndResult.empty);
      expect((await ended).recordId, isNull);
      expect(history.records, isEmpty);
      expect(notes, isEmpty);
    });

    test(
      'AI notes hand the recording to Meeting Notes and link the meeting',
      () async {
        await session.start(targetLanguage: 'zh-CN');
        await settle();
        capture.feed(2000);
        server.last.push({
          'type': 'stt_segment',
          'text': 'Hello there.',
          'segment_index': 0,
        });
        await settle();
        await session.end(notes: true, notesLanguage: 'zh');
        await eventually(
          () => notes.isNotEmpty && session.notesUploading.isEmpty,
        );
        final d = notes.single;
        expect(d.notesLanguage, 'zh');
        expect(d.error, 'pending');
        expect(d.liveTranscript, 'Hello there.');
        expect(await d.file.length(), 44 + 2000 * 32);
        expect(history.records.single.meetingId, 'mtg_1');
        expect(session.notesUploading, isEmpty);
      },
    );

    test('pausing stops the mic; the timer only counts while live', () async {
      await session.start(targetLanguage: '');
      await settle();
      now = now.add(const Duration(seconds: 10));
      session.pause();
      expect(session.isPaused, isTrue);
      expect(capture.stops, 1);
      now = now.add(const Duration(seconds: 50));
      expect(session.elapsed, const Duration(seconds: 10));
      session.resume();
      expect(capture.starts, 2);
      now = now.add(const Duration(seconds: 5));
      expect(session.elapsed, const Duration(seconds: 15));
    });

    test('the idle countdown running out ends and saves the session', () async {
      session.dispose();
      session = make(tick: const Duration(milliseconds: 10));
      await session.start(targetLanguage: 'en-US');
      await settle();
      server.last.push({
        'type': 'stt_segment',
        'text': 'Anyone there?',
        'segment_index': 0,
      });
      await settle();
      now = now.add(const Duration(seconds: 31));
      await eventually(() => session.autoEndRemaining != null);
      expect(session.autoEndRemaining, isNotNull);
      final stopped = session.autoStopped.first;
      now = now.add(const Duration(seconds: 61));
      await stopped;
      await eventually(() => !session.isActive && history.records.isNotEmpty);
      expect(session.isActive, isFalse);
      expect(history.records.single.rows.single.text, 'Anyone there?');
    });

    test('a leftover recording from a crash is cleaned up', () async {
      final f = File('${dir.path}/audio/lt1.wav');
      await f.create(recursive: true);
      make().dispose();
      expect(await f.exists(), isFalse);
    });
  });
}
