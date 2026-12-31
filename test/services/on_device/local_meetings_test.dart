import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audar/services/meetings/local_meetings.dart';
import 'package:audar/services/meetings/meeting_drafts.dart' show wavHeader;
import 'package:audar/services/meetings/meeting_models.dart';
import 'package:audar/services/meetings/on_device/meeting_polisher.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eventually.dart';
import '../../support/test_home.dart';

void main() {
  late Directory dir;

  setUp(
    () async => dir = await Directory.systemTemp.createTemp('audar-local-'),
  );
  tearDown(() => deleteTempDir(dir));

  /// A 16 kHz WAV of [seconds] where sample i has value i % 1000.
  Future<void> writeWav(File f, double seconds, {bool header = true}) async {
    final n = (seconds * 16000).round();
    final s = Int16List.fromList([for (var i = 0; i < n; i++) i % 1000]);
    await f.parent.create(recursive: true);
    await f.writeAsBytes([
      ...wavHeader(dataBytes: header ? n * 2 : 0, sampleRate: 16000),
      ...s.buffer.asUint8List(),
    ]);
  }

  group('LocalMeetingStore', () {
    test(
      'a meeting is saved as it is recorded and reads back after a restart',
      () async {
        final store = LocalMeetingStore(dir, saveDelay: Duration.zero);
        final m = await store.begin(
          at: DateTime(2026, 12, 23, 10),
          title: 'Weekly',
        );
        store.addSegment(
          m.id,
          const LocalSegment(
            startMs: 0,
            endMs: 1200,
            text: 'مرحبا',
            speaker: 'speaker_0',
          ),
          sides: {'speaker_0': SpeakerSide.call},
        );
        await store.finish(m.id, durationMs: 60000, personalNotes: 'mine');
        store.nameSpeaker(m.id, 'speaker_0', 'Hector');
        await store.flush(m.id);
        store.dispose();

        final again = LocalMeetingStore(dir);
        await again.load();
        final r = again.byId(m.listId)!;
        expect(r.recording, isFalse);
        expect(r.title, 'Weekly');
        expect(r.durationMs, 60000);
        expect(r.segments.single.text, 'مرحبا');
        expect(r.sides, {'speaker_0': SpeakerSide.call});
        expect(r.names, {'speaker_0': 'Hector'});
        final d = r.toDetail();
        expect(d.onDevice, isTrue);
        expect(d.note, isNull);
        expect(d.segments.single.speaker, 'speaker_0');
        expect(r.toSummary().sourceType, 'on-device');
        expect(r.toSummary().id, startsWith(localMeetingPrefix));
      },
    );

    test(
      'a meeting left recording by a crash is recovered with what was saved',
      () async {
        final store = LocalMeetingStore(dir, saveDelay: Duration.zero);
        final m = await store.begin(at: DateTime(2026, 12, 23, 11));
        store.addSegment(
          m.id,
          const LocalSegment(startMs: 0, endMs: 900, text: 'first'),
        );
        await store.flush(m.id);
        await writeWav(
          store.trackFile(m.id, null),
          2.5,
          header: false,
        ); // header never patched
        // no finish(): the app died

        final again = LocalMeetingStore(dir);
        await again.load();
        final r = again.byId(m.id)!;
        expect(r.recording, isFalse);
        expect(r.interrupted, isTrue);
        expect(r.durationMs, 2500);
        expect(r.segments.single.text, 'first');
        final h = ByteData.sublistView(
          await again.trackFile(m.id, null).readAsBytes(),
          0,
          44,
        );
        expect(
          h.getUint32(40, Endian.little),
          2.5 * 32000,
          reason: 'WAV header repaired',
        );
      },
    );

    test('polishing replaces the text; an empty line is removed; delete removes the folder', () async {
      final store = LocalMeetingStore(dir, saveDelay: Duration.zero);
      final m = await store.begin(at: DateTime(2026, 12, 23, 12));
      store
        ..addSegment(
          m.id,
          const LocalSegment(startMs: 0, endMs: 1000, text: 'helo'),
        )
        ..addSegment(
          m.id,
          const LocalSegment(startMs: 1000, endMs: 1300, text: ''),
        );
      store.polishSegment(m.id, 0, ' Hello. ');
      store.polishSegment(m.id, 1, '');
      final r = store.byId(m.id)!;
      expect(r.segments.single.text, 'Hello.');
      expect(r.segments.single.polished, isTrue);
      expect(r.unpolished, 0);
      await store.delete(m.id);
      expect(store.byId(m.id), isNull);
      expect(await Directory('${dir.path}/${m.id}').exists(), isFalse);
    });

    test('unreadable meeting files are skipped, not fatal', () async {
      await Directory('${dir.path}/broken').create();
      await File('${dir.path}/broken/meeting.json').writeAsString('{not json');
      final store = LocalMeetingStore(dir);
      await store.load();
      expect(store.meetings, isEmpty);
      expect(store.loaded, isTrue);
    });

    test('writes are atomic: a meeting.json is always complete JSON', () async {
      final store = LocalMeetingStore(dir, saveDelay: Duration.zero);
      final m = await store.begin(at: DateTime(2026, 12, 23, 13));
      for (var i = 0; i < 20; i++) {
        store.addSegment(
          m.id,
          LocalSegment(startMs: i * 100, endMs: i * 100 + 90, text: 'line $i'),
        );
      }
      await store.flush(m.id);
      final j = jsonDecode(
        await File('${dir.path}/${m.id}/meeting.json').readAsString(),
      ) as Map;
      expect((j['segments'] as List).length, 20);
      expect(
        await File('${dir.path}/${m.id}/meeting.json.tmp').exists(),
        isFalse,
      );
    });
  });

  group('MeetingPolisher', () {
    late LocalMeetingStore store;
    late List<int> asked; // audio lengths in ms
    late Map<int, String> answers; // start ms (approx) -> text
    var idle = true, enabled = true;
    Object? failWith;

    setUp(() {
      store = LocalMeetingStore(dir, saveDelay: Duration.zero);
      asked = [];
      answers = {};
      idle = true;
      enabled = true;
      failWith = null;
    });

    MeetingPolisher make() => MeetingPolisher(
      store: store,
      asr: (pcm) async {
        asked.add(pcm.length ~/ 32);
        if (failWith != null) throw failWith!;
        return answers[asked.length - 1] ?? 'polished ${asked.length}';
      },
      idle: () => idle,
      enabled: () => enabled,
    );

    Future<LocalMeeting> meeting(List<LocalSegment> segs) async {
      final m = await store.begin(at: DateTime(2026, 12, 23, 14));
      await writeWav(store.trackFile(m.id, null), 5);
      for (final s in segs) {
        store.addSegment(m.id, s);
      }
      await store.finish(m.id, durationMs: 5000);
      return m;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 150));

    test(
      're-transcribes each line with a margin, in order, when idle',
      () async {
        final m = await meeting(const [
          LocalSegment(startMs: 500, endMs: 1500, text: 'one'),
          LocalSegment(startMs: 2000, endMs: 2600, text: 'two'),
        ]);
        final p = make()..start();
        await eventually(() => store.byId(m.id)!.unpolished == 0);
        expect(asked, [1000 + 320, 600 + 320]);
        final r = store.byId(m.id)!;
        expect(r.segments.map((s) => s.text), ['polished 1', 'polished 2']);
        expect(r.unpolished, 0);
        p.dispose();
      },
    );

    test(
      'waits while the app is busy and does nothing with Faster quality',
      () async {
        final m = await meeting(const [
          LocalSegment(startMs: 0, endMs: 1000, text: 'one'),
        ]);
        idle = false;
        final p = make()..start();
        await settle();
        expect(asked, isEmpty);
        enabled = false;
        idle = true;
        p.poke();
        await settle();
        expect(asked, isEmpty);
        enabled = true;
        p.poke();
        await eventually(() => store.byId(m.id)!.unpolished == 0);
        expect(store.byId(m.id)!.segments.single.polished, isTrue);
        p.dispose();
      },
    );

    test('keeps the live text when the full pass hears nothing, drops lines silent in both', () async {
      final m = await meeting(const [
        LocalSegment(startMs: 0, endMs: 1000, text: 'kept'),
        LocalSegment(startMs: 1000, endMs: 2000, text: ''),
      ]);
      answers = {0: '', 1: ''};
      final p = make()..start();
      await eventually(() => store.byId(m.id)!.unpolished == 0);
      final r = store.byId(m.id)!;
      expect(r.segments.single.text, 'kept');
      expect(r.segments.single.polished, isTrue);
      p.dispose();
    });

    test(
      'a line that fails twice is left alone until the next launch',
      () async {
        final m = await meeting(const [
          LocalSegment(startMs: 0, endMs: 1000, text: 'one'),
        ]);
        failWith = StateError('model gone');
        final p = make()..start();
        await eventually(() => asked.length >= 2);
        await settle(); // it must not try a third time
        expect(asked.length, 2);
        expect(store.byId(m.id)!.segments.single.polished, isFalse);
        p.dispose();
      },
    );

    test('a meeting still being recorded is not touched', () async {
      final m = await store.begin(at: DateTime(2026, 12, 23, 15));
      await writeWav(store.trackFile(m.id, null), 2);
      store.addSegment(
        m.id,
        const LocalSegment(startMs: 0, endMs: 1000, text: 'live'),
      );
      final p = make()..start();
      await settle();
      expect(asked, isEmpty);
      p.dispose();
    });
  });

  test('readWavSlice clips to the file', () async {
    final f = File('${dir.path}/a.wav');
    await writeWav(f, 1);
    expect((await readWavSlice(f, -100, 200)).length, 200 * 32);
    expect((await readWavSlice(f, 900, 5000)).length, 100 * 32);
    expect(await readWavSlice(f, 2000, 3000), isEmpty);
    final first = Int16List.sublistView(await readWavSlice(f, 10, 11));
    expect(first.first, 160, reason: 'sample 160 is at 10 ms');
  });
}
