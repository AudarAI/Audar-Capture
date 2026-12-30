import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/services/meetings/meeting_models.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';

void main() {
  late FakeAudarHttp http;
  late MeetingsApi api;
  var refreshed = 0;

  setUp(() {
    http = meetingsHttp();
    refreshed = 0;
    api = MeetingsApi(
      apiBase: () => Uri.parse('https://api.example.com/'),
      authHeaders: () async => {'Authorization': 'Bearer at-1'},
      onUnauthorized: () async => refreshed++,
      http: http.request,
      uploader: FakeUploader().call,
    );
  });

  test(
    'create sends the recording metadata and parses the upload ticket',
    () async {
      final t = await api.create(
        filename: 'meeting.wav',
        contentType: 'audio/wav',
        notesLanguage: 'zh',
        title: '  Standup ',
        personalNotes: '- remember budget',
      );
      expect(t.meetingId, 'mtg-1');
      expect(t.uploadUrl.host, 's3.example');
      expect(t.maxBytes, 500 * 1024 * 1024);
      final call = http.calls.single;
      expect(call.url.toString(), 'https://api.example.com/v1/speech/meetings');
      expect(call.headers['Authorization'], 'Bearer at-1');
      expect(call.body, {
        'filename': 'meeting.wav',
        'content_type': 'audio/wav',
        'source_type': 'recording',
        'notes_language': 'zh',
        'title': 'Standup',
        'personal_notes': '- remember budget',
      });
    },
  );

  test('a blank title is omitted so the server can name the meeting', () async {
    await api.create(filename: 'a.wav', title: '   ', personalNotes: '');
    expect((http.calls.single.body as Map).containsKey('title'), isFalse);
    expect(
      (http.calls.single.body as Map).containsKey('personal_notes'),
      isFalse,
    );
  });

  test('list passes query, limit and offset', () async {
    http.on(
      'GET /v1/speech/meetings',
      (_, _) => FakeAudarHttp.ok({
        'meetings': [meetingJson('a', status: 'summarising'), meetingJson('b')],
        'total': 7,
      }),
    );
    final r = await api.list(query: ' budget ', limit: 30, offset: 30);
    expect(http.calls.single.url.queryParameters, {
      'q': 'budget',
      'limit': '30',
      'offset': '30',
    });
    expect(r.total, 7);
    expect(r.meetings.map((m) => m.stage), [
      MeetingStage.processing,
      MeetingStage.done,
    ]);
  });

  test('get parses segments, note and speaker names', () async {
    http.on(
      'GET /v1/speech/meetings/mtg-1',
      (_, _) => FakeAudarHttp.ok(
        meetingJson(
          'mtg-1',
          note: noteJson(),
          speakers: [
            {'speaker_label': 'SPEAKER_01', 'display_name': 'Sara'},
          ],
        ),
      ),
    );
    final d = await api.get('mtg-1');
    expect(d.title, 'Weekly sync');
    expect(d.stage, MeetingStage.done);
    expect(d.segments.map((s) => s.startMs), [0, 2600]);
    expect(d.speakers, {'SPEAKER_01': 'Sara'});
    expect(d.note!.summaryMd, contains('Ship on **Friday**'));
    expect(d.note!.actionItems, ['Prepare release notes — Sara (2026-10-24)']);
    expect(d.note!.decisions, ['Ship Friday']);
    expect(d.summary.createdAt, DateTime.utc(2026, 10, 22, 9, 30).toLocal());
  });

  test('a 401 forces a token refresh and retries once', () async {
    var n = 0;
    http.on(
      'GET /v1/speech/meetings/mtg-1',
      (_, _) => ++n == 1
          ? FakeAudarHttp.fail(401)
          : FakeAudarHttp.ok(meetingJson('mtg-1')),
    );
    await api.get('mtg-1');
    expect(refreshed, 1);
    expect(n, 2);
  });

  test('API errors surface as AudarApiException', () async {
    http.on(
      'POST /v1/speech/meetings/mtg-1/notes',
      (_, _) => FakeAudarHttp.fail(402, 'insufficient balance'),
    );
    await expectLater(
      api.regenerateNotes('mtg-1'),
      throwsA(
        isA<AudarApiException>()
            .having((e) => e.status, 'status', 402)
            .having((e) => e.message, 'message', 'insufficient balance'),
      ),
    );
  });

  test(
    'patch, rename speaker, edit note and delete hit the documented routes',
    () async {
      http
        ..on(
          'PATCH /v1/speech/meetings/mtg-1',
          (_, _) => FakeAudarHttp.ok(meetingJson('mtg-1', title: 'Renamed')),
        )
        ..on(
          'PUT /v1/speech/meetings/mtg-1/speakers/SPEAKER%2000',
          (_, _) => FakeAudarHttp.ok({
            'speaker_label': 'SPEAKER 00',
            'display_name': 'Ada',
          }),
        )
        ..on(
          'PATCH /v1/speech/meetings/mtg-1/notes/3',
          (_, _) => FakeAudarHttp.ok(noteJson(version: 3, md: 'edited')),
        );
      expect((await api.patch('mtg-1', title: 'Renamed')).title, 'Renamed');
      await api.renameSpeaker('mtg-1', 'SPEAKER 00', 'Ada');
      expect(
        (await api.editNote('mtg-1', 3, summaryMd: 'edited')).summaryMd,
        'edited',
      );
      await api.delete('mtg-1');
      expect(http.routesCalled, [
        'PATCH /v1/speech/meetings/mtg-1',
        'PUT /v1/speech/meetings/mtg-1/speakers/SPEAKER%2000',
        'PATCH /v1/speech/meetings/mtg-1/notes/3',
        'DELETE /v1/speech/meetings/mtg-1',
      ]);
      expect(http.calls[0].body, {'title': 'Renamed'});
      expect(http.calls[1].url.toString(), endsWith('/speakers/SPEAKER%2000'));
      expect(http.calls[1].body, {'display_name': 'Ada'});
      expect(http.calls[2].body, {'summary_md': 'edited'});
    },
  );

  test('export accepts a raw body or an enveloped one', () async {
    http.on(
      'GET /v1/speech/meetings/mtg-1/export',
      (_, _) => (status: 200, body: '# Notes\n\n- a'),
    );
    expect(await api.export('mtg-1'), '# Notes\n\n- a');
    expect(http.calls.last.url.queryParameters, {'format': 'md'});
    http.on(
      'GET /v1/speech/meetings/mtg-1/export',
      (_, _) => FakeAudarHttp.ok({'content': 'plain', 'filename': 'x.txt'}),
    );
    expect(await api.export('mtg-1', format: 'txt'), 'plain');
    http.on(
      'GET /v1/speech/meetings/mtg-1/export',
      (_, _) =>
          (status: 200, body: jsonEncode({'code': 0, 'data': 'enveloped'})),
    );
    expect(await api.export('mtg-1'), 'enveloped');
  });

  test('stage mapping and speaker display names', () {
    expect(meetingStageOf('uploading'), MeetingStage.uploading);
    expect(meetingStageOf('transcribing'), MeetingStage.processing);
    expect(meetingStageOf('summarising'), MeetingStage.processing);
    expect(meetingStageOf('DONE'), MeetingStage.done);
    expect(meetingStageOf('failed'), MeetingStage.failed);
    expect(meetingStageOf('something-new'), MeetingStage.processing);
    String n(int i) => 'Speaker $i';
    expect(speakerDisplayName('SPEAKER_00', const {}, n), 'Speaker 1');
    expect(speakerDisplayName('speaker_2', const {}, n), 'Speaker 3');
    expect(
      speakerDisplayName('SPEAKER_00', const {'SPEAKER_00': 'Sara'}, n),
      'Sara',
    );
    expect(speakerDisplayName('Host', const {}, n), 'Host');
  });
}
