import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/services/meetings/meeting_recorder.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';

void main() {
  late Directory dir;
  late FakeAudarServer server;
  late FakeAudarHttp http;
  late FakeUploader uploader;
  late FakeCapture capture;
  late MeetingDraftStore drafts;
  late MeetingRecorder recorder;
  var now = DateTime(2026, 10, 22, 9, 30);
  var autoEnd = false;

  MeetingRecorder make({Duration tick = const Duration(seconds: 1)}) {
    final tokens = AudarTokenProvider.apiKey(
      apiBase: Uri.parse('https://api.example.com'),
      apiKey: 'k',
      http: http.request,
    );
    return MeetingRecorder(
      capture: capture,
      api: MeetingsApi(
        apiBase: () => Uri.parse('https://api.example.com'),
        authHeaders: () async => {'Authorization': 'Bearer at-1'},
        http: http.request,
        uploader: uploader.call,
      ),
      drafts: drafts,
      liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
        tokens: tokens,
        connector: server.connect,
        wsBase: Uri.parse('wss://api.example.com'),
        elapsedMs: elapsedMs,
      ),
      microphoneId: () => 'mic-2',
      notesLanguage: () => 'zh',
      autoEndEnabled: () => autoEnd,
      tickEvery: tick,
      clock: () => now,
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('audar-meetings-');
    server = FakeAudarServer();
    scriptLiveServer(server);
    http = meetingsHttp();
    uploader = FakeUploader();
    capture = FakeCapture();
    drafts = MeetingDraftStore(dir);
    now = DateTime(2026, 10, 22, 9, 30);
    autoEnd = false;
    recorder = make();
  });

  tearDown(() async {
    recorder.dispose();
    await dir.delete(recursive: true);
  });

  test('records to a WAV draft, uploads it and starts processing', () async {
    final created = <String>[];
    recorder.created.listen(created.add);
    await recorder.start(title: 'Standup');
    await settle();
    expect(recorder.phase, MeetingRecPhase.recording);
    expect(capture.lastDevice, 'mic-2');
    expect(drafts.drafts.single.title, 'Standup');
    expect(recorder.live!.value.status, LiveStatus.live);

    capture.feed(1500);
    await settle();
    server.last.partial('we ship', segment: 0);
    server.last.segment(0, 'We ship Friday.');
    await settle();
    expect(recorder.live!.value.segments.single.text, 'We ship Friday.');
    expect(
      server.last.audioBytes,
      1500 * 32,
      reason: 'live session gets 16 kHz audio',
    );

    recorder.personalNotes = '- budget';
    now = now.add(const Duration(minutes: 3));
    await recorder.stop();
    await settle();

    expect(created, ['mtg-1']);
    expect(recorder.phase, MeetingRecPhase.idle);
    expect(http.routesCalled.where((r) => r.contains('/meetings')), [
      'POST /v1/speech/meetings',
      'POST /v1/speech/meetings/mtg-1/start',
    ]);
    final create =
        http.calls.firstWhere((c) => c.url.path == '/v1/speech/meetings').body
            as Map;
    expect(create['title'], 'Standup');
    expect(create['personal_notes'], '- budget');
    expect(create['notes_language'], 'zh');
    expect(create['content_type'], 'audio/wav');
    expect(create['filename'], 'meeting-2026-10-22-0930.wav');

    final wav = uploader.uploads.single.bytes;
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    final v = ByteData.sublistView(wav);
    expect(v.getUint32(24, Endian.little), 16000, reason: 'sample rate');
    expect(
      v.getUint32(40, Endian.little),
      1500 * 32,
      reason: 'data size patched on close',
    );
    expect(wav.length, 44 + 1500 * 32);
    expect(drafts.drafts, isEmpty, reason: 'uploaded drafts are removed');
    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.wav')),
      isEmpty,
    );
  });

  test(
    'a failed upload keeps the draft; retry reuses it and succeeds',
    () async {
      uploader.error = Exception('connection reset');
      await recorder.start();
      await settle();
      capture.feed(2000);
      await settle();
      await recorder.stop();
      await settle();
      expect(recorder.phase, MeetingRecPhase.failed);
      expect(recorder.failure, MeetingFailure.upload);
      final draft = drafts.drafts.single;
      expect(draft.error, contains('connection reset'));
      expect(draft.meetingId, isNull);
      expect(
        http.routesCalled,
        contains('DELETE /v1/speech/meetings/mtg-1'),
        reason: 'half-created meeting is dropped',
      );

      uploader.error = null;
      recorder.acknowledge();
      final created = <String>[];
      recorder.created.listen(created.add);
      await recorder.retry(draft.id);
      await settle();
      expect(created, ['mtg-1']);
      expect(drafts.drafts, isEmpty);
      expect(uploader.uploads.single.bytes.length, 44 + 2000 * 32);
    },
  );

  test('a recording under a second is not uploaded', () async {
    await recorder.start();
    await settle();
    capture.feed(300);
    await settle();
    await recorder.stop();
    expect(recorder.phase, MeetingRecPhase.failed);
    expect(recorder.failure, MeetingFailure.noAudio);
    expect(drafts.drafts, isEmpty);
    expect(http.routesCalled.where((r) => r.contains('/meetings')), isEmpty);
  });

  test('pause stops the microphone and the clock; resume continues', () async {
    await recorder.start();
    await settle();
    now = now.add(const Duration(seconds: 30));
    expect(recorder.elapsed, const Duration(seconds: 30));
    recorder.pause();
    expect(capture.stops, 1);
    now = now.add(const Duration(minutes: 5));
    expect(recorder.elapsed, const Duration(seconds: 30));
    recorder.resume();
    expect(capture.starts, 2);
    now = now.add(const Duration(seconds: 10));
    expect(recorder.elapsed, const Duration(seconds: 40));
    await recorder.discard();
    expect(recorder.phase, MeetingRecPhase.idle);
    expect(drafts.drafts, isEmpty);
  });

  test('auto-end: a minute without speech starts a countdown that stops the meeting', () async {
    recorder.dispose();
    recorder = make(tick: const Duration(milliseconds: 5));
    autoEnd = true;
    final created = <String>[];
    recorder.created.listen(created.add);
    await recorder.start();
    await settle();
    capture.feed(1200);
    now = now.add(const Duration(seconds: 59));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, isNull);
    now = now.add(const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, const Duration(seconds: 60));

    // Speech hides the reminder.
    server.last.partial('anyone there', segment: 0);
    await settle();
    expect(recorder.autoEndRemaining, isNull);

    // "Keep recording" asks again after another idle minute; then it stops.
    now = now.add(const Duration(seconds: 61));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, isNotNull);
    recorder.keepRecording();
    expect(recorder.autoEndRemaining, isNull);
    now = now.add(const Duration(seconds: 61));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    now = now.add(const Duration(seconds: 61));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await settle();
    expect(created, ['mtg-1']);
  });

  test('auto-end: the meeting app letting go of the mic reminds, and running out stops', () async {
    recorder.dispose();
    recorder = make(tick: const Duration(milliseconds: 5));
    autoEnd = true;
    DateTime? snoozed;
    final stopped = <void>[];
    recorder.meetingAppsChanged(true); // Zoom already on the mic
    await recorder.start();
    await settle();
    recorder.autoStopped.listen(stopped.add);
    capture.feed(1200);

    recorder.meetingAppsChanged(false);
    now = now.add(const Duration(seconds: 6));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.end.reason?.name, 'appRelease');
    // The app takes the mic again: the reminder goes away.
    recorder.meetingAppsChanged(true);
    expect(recorder.autoEndRemaining, isNull);

    // Released again → reminds again; the countdown runs out → stop + upload.
    recorder.meetingAppsChanged(false);
    now = now.add(const Duration(seconds: 6));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, const Duration(seconds: 60));
    now = now.add(const Duration(seconds: 60));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await settle();
    expect(stopped, hasLength(1));
    expect(uploader.uploads, hasLength(1));
    expect(snoozed, isNull);
  });

  test('snooze mutes end reminders until the time is up', () async {
    recorder.dispose();
    DateTime? until;
    recorder = MeetingRecorder(
      capture: capture,
      api: MeetingsApi(
        apiBase: () => Uri.parse('https://x'),
        authHeaders: () async => {},
        http: http.request,
      ),
      drafts: drafts,
      liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
        tokens: AudarTokenProvider.apiKey(
          apiBase: Uri.parse('https://x'),
          apiKey: 'k',
          http: http.request,
        ),
        connector: server.connect,
        wsBase: Uri.parse('wss://x'),
        elapsedMs: elapsedMs,
      ),
      autoEndEnabled: () => true,
      snoozedUntil: () => until,
      setSnoozedUntil: (t) => until = t,
      tickEvery: const Duration(milliseconds: 5),
      clock: () => now,
    );
    await recorder.start();
    await settle();
    now = now.add(const Duration(seconds: 61));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, isNotNull);
    recorder.snoozeEndReminders(15);
    expect(until, now.add(const Duration(minutes: 15)));
    expect(recorder.autoEndRemaining, isNull);
    now = now.add(const Duration(minutes: 5));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, isNull, reason: 'snoozed');
    now = now.add(const Duration(minutes: 11));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(recorder.autoEndRemaining, isNotNull);
    await recorder.discard();
  });

  test(
    'an interrupted recording is recovered as a draft with a repaired header',
    () async {
      final file = drafts.fileFor('m1');
      final w = await WavFileWriter.create(file, sampleRate: 16000);
      w.add(Uint8List(64000)); // 2 s
      // Wait for the writer to reach the disk instead of guessing a delay.
      await _eventually(() => file.lengthSync() >= 44 + 64000);
      drafts.put(MeetingDraft(id: 'm1', path: file.path, createdAt: now));
      final tiny = drafts.fileFor('m2')..writeAsBytesSync(Uint8List(1000));
      drafts.put(MeetingDraft(id: 'm2', path: tiny.path, createdAt: now));
      // Simulate a crash: the writer is never closed.

      final reloaded = MeetingDraftStore(dir);
      final r = MeetingRecorder(
        capture: capture,
        api: MeetingsApi(
          apiBase: () => Uri.parse('https://x'),
          authHeaders: () async => {},
        ),
        drafts: reloaded,
        liveTranscriber: (_) => throw UnimplementedError(),
      );
      // Recovery runs in the background: wait until it has dropped the stub
      // and marked the real draft, however slow the machine is.
      await _eventually(
        () =>
            reloaded.drafts.length == 1 && reloaded.drafts.single.error != null,
      );
      expect(reloaded.drafts.map((d) => d.id), [
        'm1',
      ], reason: 'stubs under 45 KB are dropped');
      expect(reloaded.drafts.single.error, 'interrupted');
      expect(reloaded.drafts.single.durationMs, 2000);
      final v = ByteData.sublistView(file.readAsBytesSync());
      expect(v.getUint32(40, Endian.little), 64000);
      r.dispose();
      // The crashed writer's handle would be gone with its process; close it
      // so the folder can be deleted (Windows refuses while a file is open).
      await w.close();
    },
  );
}

/// Polls [done] every 10 ms for up to 5 s; the following expectations report
/// what is still wrong if it never becomes true.
Future<void> _eventually(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
