import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audar/platform/meeting_detect_native.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_audio_capture.dart';

import 'fake_audar_server.dart';

/// Microphone the test feeds by hand.
class FakeCapture implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  int starts = 0, stops = 0;
  String? lastDevice;

  @override
  String get codec => 'pcm';

  @override
  Stream<AudioFrame> start({String? deviceId}) {
    starts++;
    lastDevice = deviceId;
    return (ctl = StreamController<AudioFrame>()).stream;
  }

  /// [ms] of 24 kHz s16le audio at a constant sample value.
  void feed(int ms, {int sample = 1000, double level = 0.5}) {
    final n = 24 * ms;
    final b = ByteData(n * 2);
    for (var i = 0; i < n; i++) {
      b.setInt16(i * 2, sample, Endian.little);
    }
    ctl?.add(AudioFrame(b.buffer.asUint8List(), level: level));
  }

  @override
  Future<void> stop() async {
    stops++;
    unawaited(ctl?.close());
    ctl = null;
  }
}

/// Fake presigned-URL PUT: records what was uploaded.
class FakeUploader {
  final List<({Uri url, Uint8List bytes, String? contentType})> uploads = [];
  Object? error;

  Future<void> call(
    Uri url,
    File file, {
    String? contentType,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (error case final e?) throw e;
    final bytes = await file.readAsBytes();
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    uploads.add((url: url, bytes: bytes, contentType: contentType));
  }
}

/// A meeting as `GET /meetings/{id}` returns it.
Map<String, Object?> meetingJson(
  String id, {
  String title = 'Weekly sync',
  String status = 'done',
  String sourceType = 'recording',
  List<Map<String, Object?>>? segments,
  Map<String, Object?>? note,
  List<Map<String, Object?>> speakers = const [],
  String? errorDetail,
  String? personalNotes,
}) => {
  'id': id,
  'title': title,
  'status': status,
  'source_type': sourceType,
  'duration_seconds': 754.0,
  'transcript_language': 'en',
  'notes_language': 'auto',
  'created_at': '2026-10-22T09:30:00Z',
  'updated_at': '2026-10-22T09:45:00Z',
  'error_detail': ?errorDetail,
  'personal_notes': ?personalNotes,
  'has_audio': true,
  'segments':
      segments ??
      [
        {
          'idx': 0,
          'speaker': 'SPEAKER_00',
          'start_ms': 0,
          'end_ms': 2500,
          'text': 'Morning everyone.',
        },
        {
          'idx': 1,
          'speaker': 'SPEAKER_01',
          'start_ms': 2600,
          'end_ms': 6100,
          'text': 'Let us ship on Friday.',
        },
      ],
  'note': ?note,
  'speakers': speakers,
};

Map<String, Object?> noteJson({
  int version = 1,
  String md = '## Summary\n\n- Ship on **Friday**\n- Owner: Sara',
}) => {
  'version': version,
  'overview': 'Release planning',
  'key_points': [
    {
      'title': 'Release',
      'points': ['Friday'],
    },
  ],
  'next_steps': null,
  'summary_md': md,
  'topics': [],
  'decisions': ['Ship Friday'],
  'action_items': [
    {'task': 'Prepare release notes', 'owner': 'Sara', 'due': '2026-10-24'},
  ],
  'llm_model': 'audar-notes-1',
  'notes_language': 'en',
  'edited_by_user': false,
  'created_at': '2026-10-22T09:45:00Z',
};

/// Signed-in HTTP fake with the Meeting Notes routes a happy path needs.
FakeAudarHttp meetingsHttp({List<Map<String, Object?>> list = const []}) {
  final http = signedInAudarHttp();
  http
    ..on(
      'GET /v1/speech/meetings',
      (_, _) => FakeAudarHttp.ok({'meetings': list, 'total': list.length}),
    )
    ..on(
      'POST /v1/speech/meetings',
      (_, _) => FakeAudarHttp.ok({
        'meeting_id': 'mtg-1',
        'upload_url': 'https://s3.example/upload/mtg-1?sig=x',
        'method': 'PUT',
        'expires_in': 900,
        'max_bytes': 500 * 1024 * 1024,
      }),
    )
    ..on(
      'POST /v1/speech/meetings/mtg-1/start',
      (_, _) => FakeAudarHttp.ok(
        meetingJson('mtg-1', status: 'transcribing')..remove('segments'),
      ),
    )
    ..on('DELETE /v1/speech/meetings/mtg-1', (_, _) => FakeAudarHttp.ok(null));
  return http;
}

/// Live transcriber server script: `ready` on connect, `final` after `stop`.
void scriptLiveServer(FakeAudarServer server) {
  server.onConnect = (s) => s.ready();
  server.onText = (s, m) {
    if (m['type'] == 'stop') {
      s.finalText('');
      s.closeWith(1000);
    }
  };
}

/// Lets queued microtasks and zero-length timers run.
Future<void> settle([int rounds = 20]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Meeting detection without CoreAudio: the test reports mic users.
class FakeDetectPlatform implements MeetingDetectPlatform {
  final apps = StreamController<List<MicApp>>.broadcast(sync: true);
  final start_ = StreamController<void>.broadcast(sync: true);
  final dismissed = StreamController<void>.broadcast(sync: true);
  final shown = <String>[];
  bool supported = true, running = false;
  int hides = 0;

  void report(List<MicApp> list) => apps.add(list);

  @override
  Future<bool> start() async {
    running = true;
    return supported;
  }

  @override
  Future<void> stop() async => running = false;
  @override
  Stream<List<MicApp>> get micApps => apps.stream;
  @override
  Future<void> showPopup({
    required String appName,
    required String bundleId,
    required MeetingDetectTexts texts,
  }) async => shown.add('$appName|$bundleId|${texts.title}');
  @override
  Future<void> hidePopup() async => hides++;
  @override
  Stream<void> get popupStart => start_.stream;
  @override
  Stream<void> get popupDismissed => dismissed.stream;

  /// End reminder: the seconds shown on each update; null after a hide.
  final endShown = <int?>[];
  final end = StreamController<MeetingEndChoice>.broadcast(sync: true);
  int mainWindowShown = 0;

  @override
  bool get hasNativePopups => true;
  @override
  Future<void> showEndReminder({
    required MeetingEndTexts texts,
    required int seconds,
  }) async => endShown.add(seconds);
  @override
  Future<void> hideEndReminder() async => endShown.add(null);
  @override
  Stream<MeetingEndChoice> get endChoices => end.stream;
  @override
  Future<void> showMainWindow() async => mainWindowShown++;
}

/// System audio for tests: [feed] pushes 16 kHz samples, [fail] breaks it.
class FakeSystemAudio implements SystemAudioCapture {
  FakeSystemAudio({this.supported = true});

  @override
  final bool supported;
  StreamController<Uint8List>? ctl;
  int starts = 0, stops = 0;

  @override
  Stream<Uint8List> start() {
    starts++;
    return (ctl = StreamController<Uint8List>()).stream;
  }

  /// [ms] of 16 kHz s16le at a constant sample value.
  void feed(int ms, {int sample = 500}) {
    final b = ByteData(16 * ms * 2);
    for (var i = 0; i < 16 * ms; i++) {
      b.setInt16(i * 2, sample, Endian.little);
    }
    ctl?.add(b.buffer.asUint8List());
  }

  void fail() => ctl?.addError(StateError('the tap stopped'));

  @override
  Future<void> stop() async {
    stops++;
    final c = ctl;
    ctl = null;
    await c?.close();
  }
}
