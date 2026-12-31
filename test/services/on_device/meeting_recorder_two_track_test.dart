import 'dart:io';
import 'dart:typed_data';

import 'package:audar/core/audio/two_track_mixer.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/meetings/local_meetings.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/services/meetings/meeting_recorder.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audar_server.dart';
import '../../support/fake_meetings.dart';
import '../../support/test_home.dart';

/// An on-device transcriber that writes one line when it stops.
class FakeOnDevice extends ValueNotifier<LiveTranscript>
    implements MeetingTranscriber {
  FakeOnDevice(this.onSegment, this.systemAudioPending)
    : super(const LiveTranscript());
  final void Function(LiveSegment) onSegment;
  final bool Function() systemAudioPending;
  int samples = 0;
  bool sawSystem = false;

  @override
  void start() => value = value.copyWith(
    status: LiveStatus.live,
    labels: SpeakerLabels.speakers,
  );

  @override
  void addAudio(MeetingAudio audio) {
    samples += audio.samples;
    sawSystem |= audio.system != null;
  }

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  Future<void> stop() async {
    const seg = LiveSegment(
      startMs: 0,
      endMs: 900,
      text: 'From the call.',
      speaker: 'speaker_0',
    );
    value = value.copyWith(
      segments: [seg],
      sides: {'speaker_0': SpeakerSide.call},
      status: LiveStatus.stopped,
    );
    onSegment(seg);
  }
}

void main() {
  late Directory dir;
  late FakeAudarServer server;
  late FakeAudarHttp http;
  late FakeUploader uploader;
  late FakeCapture capture;
  late FakeSystemAudio system;
  late MeetingDraftStore drafts;
  late LocalMeetingStore local;
  late MeetingRecorder recorder;
  var onDevice = false, record = true, allowed = true;
  FakeOnDevice? live;
  final saved = <String>[];

  MeetingRecorder make({bool supported = true}) {
    system = FakeSystemAudio(supported: supported);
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
      systemAudio: system,
      recordSystemAudio: () => record,
      systemAudioAllowed: () async => allowed,
      onDevice: () => onDevice,
      local: local,
      onDeviceTranscriber: (onSegment, pending) =>
          live = FakeOnDevice(onSegment, pending),
      onLocalSaved: saved.add,
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('audar-two-track-');
    server = FakeAudarServer();
    scriptLiveServer(server);
    http = meetingsHttp();
    uploader = FakeUploader();
    capture = FakeCapture();
    drafts = MeetingDraftStore(dir);
    local = LocalMeetingStore(
      Directory('${dir.path}/local'),
      saveDelay: Duration.zero,
    );
    onDevice = false;
    record = true;
    allowed = true;
    live = null;
    saved.clear();
    recorder = make();
  });

  tearDown(() async {
    recorder.dispose();
    await deleteTempDir(dir);
  });

  List<int> wavSamples(Uint8List wav) =>
      Int16List.sublistView(wav, 44).toList();

  test(
    'cloud meetings upload the mix of the microphone and what the Mac plays',
    () async {
      await recorder.start();
      await settle();
      expect(recorder.systemAudioState, SystemAudioState.capturing);
      system.feed(1000, sample: 500);
      capture.feed(1000, sample: 1000);
      await settle();
      await recorder.stop();
      await settle();
      final samples = wavSamples(uploader.uploads.single.bytes);
      expect(samples.length, 16000);
      expect(samples.toSet(), {1500}, reason: 'mic 1000 + system 500');
      expect(system.stops, 1);
    },
  );

  test('on-device meetings tell the transcriber while system audio is still starting', () async {
    onDevice = true;
    await recorder.start();
    await settle();
    final pending = live!.systemAudioPending;
    expect(pending(), isTrue, reason: 'capture started, nothing arrived yet');
    capture.feed(1000, sample: 1000);
    await settle();
    expect(pending(), isTrue, reason: 'microphone alone does not settle it');
    system.feed(1000, sample: 500);
    capture.feed(1000, sample: 1000);
    await settle();
    expect(pending(), isFalse, reason: 'call audio arrived');
    await recorder.stop();
    await settle();
  });

  test(
    'system audio that is off, refused or unsupported is never pending',
    () async {
      onDevice = true;
      for (final (rec, ok, supported) in [
        (false, true, true),
        (true, false, true),
        (true, true, false),
      ]) {
        record = rec;
        allowed = ok;
        recorder.dispose();
        recorder = make(supported: supported);
        await recorder.start();
        await settle();
        expect(
          live!.systemAudioPending(),
          isFalse,
          reason: 'record=$rec allowed=$ok supported=$supported',
        );
        await recorder.stop();
        await settle();
      }
    },
  );

  test('without the permission the microphone records alone and the screen says why', () async {
    allowed = false;
    await recorder.start();
    await settle();
    expect(recorder.systemAudioState, SystemAudioState.notAllowed);
    expect(system.starts, 0, reason: 'nothing to capture but silence');
    capture.feed(1000, sample: 1000);
    await settle();
    await recorder.stop();
    await settle();
    expect(wavSamples(uploader.uploads.single.bytes).toSet(), {1000});
  });

  test(
    'system audio failing mid-meeting leaves the microphone recording',
    () async {
      await recorder.start();
      await settle();
      system.feed(500, sample: 500);
      capture.feed(500, sample: 1000);
      await settle();
      system.fail();
      await settle();
      expect(recorder.systemAudioState, SystemAudioState.failed);
      expect(recorder.phase, MeetingRecPhase.recording);
      capture.feed(500, sample: 1000);
      await settle();
      await recorder.stop();
      await settle();
      final s = wavSamples(uploader.uploads.single.bytes);
      expect(s.length, 16000);
      expect(s.sublist(0, 8000).toSet(), {1500});
      expect(s.sublist(8000).toSet(), {1000});
    },
  );

  test(
    'the setting off, or an older Mac, records the microphone only',
    () async {
      record = false;
      await recorder.start();
      await settle();
      expect(recorder.systemAudioState, SystemAudioState.off);
      expect(system.starts, 0);
      await recorder.discard();
      recorder.dispose();

      record = true;
      recorder = make(supported: false);
      await recorder.start();
      await settle();
      expect(recorder.systemAudioState, SystemAudioState.unsupported);
      await recorder.discard();
    },
  );

  test('pause stops both tracks and resume starts them again', () async {
    await recorder.start();
    await settle();
    recorder.pause();
    await settle();
    expect(system.stops, 1);
    recorder.resume();
    await settle();
    expect(system.starts, 2);
    expect(recorder.systemAudioState, SystemAudioState.capturing);
    await recorder.discard();
  });

  group('on this Mac', () {
    setUp(() => onDevice = true);

    test('is transcribed live, saved locally with its recording, and nothing is uploaded', () async {
      final created = <String>[];
      recorder.created.listen(created.add);
      await recorder.start(title: 'Design review');
      await settle();
      expect(recorder.isOnDevice, isTrue);
      expect(drafts.drafts, isEmpty, reason: 'no upload draft');
      system.feed(1500, sample: 300);
      capture.feed(1500, sample: 700);
      await settle();
      expect(live!.samples, 24000);
      expect(live!.sawSystem, isTrue);
      recorder.personalNotes = 'ask about the budget';
      await recorder.stop();
      await settle();

      expect(uploader.uploads, isEmpty);
      expect(http.routesCalled.where((r) => r.contains('/meetings')), isEmpty);
      final m = local.meetings.single;
      expect(created, [m.listId]);
      expect(saved, [m.id]);
      expect(m.recording, isFalse);
      expect(m.title, 'Design review');
      expect(m.personalNotes, 'ask about the budget');
      expect(m.durationMs, 1500);
      expect(m.segments.single.text, 'From the call.');
      expect(m.sides, {'speaker_0': SpeakerSide.call});
      // The two tracks are kept apart, sample-aligned.
      expect(
        wavSamples(await local.trackFile(m.id, 'mic').readAsBytes()).toSet(),
        {700},
      );
      expect(
        wavSamples(await local.trackFile(m.id, 'system').readAsBytes()).toSet(),
        {300},
      );
      expect(
        await local.trackFile(m.id, null).exists(),
        isFalse,
        reason: 'no mixed file',
      );
      expect(recorder.phase, MeetingRecPhase.idle);
      expect(recorder.isOnDevice, isFalse);
    });

    test('without call audio there is no system track file', () async {
      allowed = false;
      await recorder.start();
      await settle();
      capture.feed(1500, sample: 700);
      await settle();
      await recorder.stop();
      await settle();
      final m = local.meetings.single;
      expect(await local.trackFile(m.id, 'mic').exists(), isTrue);
      expect(await local.trackFile(m.id, 'system').exists(), isFalse);
    });

    test('under a second of audio is not kept', () async {
      await recorder.start();
      await settle();
      capture.feed(300);
      await settle();
      await recorder.stop();
      await settle();
      expect(recorder.failure, MeetingFailure.noAudio);
      expect(local.meetings, isEmpty);
    });

    test('discarding deletes the meeting and its recording', () async {
      await recorder.start();
      await settle();
      final id = local.meetings.single.id;
      capture.feed(1500);
      await settle();
      await recorder.discard();
      expect(local.meetings, isEmpty);
      expect(await Directory('${local.dir.path}/$id').exists(), isFalse);
    });
  });
}
