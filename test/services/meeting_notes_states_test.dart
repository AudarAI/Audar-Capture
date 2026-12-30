import 'dart:io';

import 'package:audar/services/meetings/meeting_models.dart';
import 'package:audar/services/meetings/meeting_notes_controllers.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';

/// The note #28 reports: a `ready` meeting whose notes came back with every
/// content field empty.
Map<String, Object?> emptyNoteJson({int version = 1}) => {
  'version': version,
  'overview': '',
  'key_points': [],
  'next_steps': null,
  'summary_md': '',
  'topics': [],
  'decisions': [],
  'action_items': [],
  'llm_model': 'audar-notes-1',
  'notes_language': 'en',
  'edited_by_user': false,
  'created_at': '2026-10-22T09:45:00Z',
};

void main() {
  group('MeetingNote.isEmpty', () {
    test('the #28 note, every content field empty, is empty', () {
      final n = MeetingNote.fromJson(emptyNoteJson());
      expect(n.isEmpty, isTrue);
      expect(n.hasContent, isFalse);
    });

    test('whitespace and blank list entries count as nothing', () {
      final n = MeetingNote.fromJson({
        ...emptyNoteJson(),
        'overview': '  \n ',
        'summary_md': '\n\n  ',
        'next_steps': '   ',
        'key_points': [
          {
            'title': ' ',
            'points': ['', '  '],
          },
        ],
        'decisions': ['  '],
        'action_items': [
          {'task': '   '},
        ],
      });
      expect(n.isEmpty, isTrue);
    });

    test('metadata alone (version, language, edited flag) is not content', () {
      final n = MeetingNote.fromJson({
        ...emptyNoteJson(version: 4),
        'edited_by_user': true,
        'notes_language': 'ar',
      });
      expect(n.isEmpty, isTrue);
    });

    test('any one content field makes a note non-empty', () {
      final cases = <String, Map<String, Object?>>{
        'overview': {'overview': 'Release planning'},
        'summary_md': {'summary_md': '## Summary'},
        'next_steps': {'next_steps': 'Book the room'},
        'key point title': {
          'key_points': [
            {'title': 'Release', 'points': []},
          ],
        },
        'key point line': {
          'key_points': [
            {
              'title': '',
              'points': ['Friday'],
            },
          ],
        },
        'decision': {
          'decisions': ['تم تحديد موعد الاجتماع القادم يوم الخميس'],
        },
        'action item': {
          'action_items': [
            {'task': 'Send the agenda'},
          ],
        },
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(
          MeetingNote.fromJson({...emptyNoteJson(), ...value}).isEmpty,
          isFalse,
          reason: key,
        );
      }
    });

    test('a normal note has content', () {
      expect(MeetingNote.fromJson(noteJson()).hasContent, isTrue);
    });
  });

  group('MeetingDetailController notes', () {
    late FakeAudarHttp http;
    late MeetingsApi api;
    late MeetingDetailController ctl;
    var notesCalls = 0;
    var notesReply = FakeAudarHttp.ok(noteJson(version: 2));

    MeetingDetailController make({
      Map<String, Object?>? note,
      bool withNote = true,
    }) {
      http.on(
        'GET /v1/speech/meetings/mtg-1',
        (_, _) => FakeAudarHttp.ok(
          meetingJson('mtg-1', note: withNote ? (note ?? noteJson()) : null),
        ),
      );
      return ctl = MeetingDetailController(
        api: api,
        id: 'mtg-1',
        saveDebounce: const Duration(milliseconds: 10),
      );
    }

    setUp(() {
      notesCalls = 0;
      notesReply = FakeAudarHttp.ok(noteJson(version: 2));
      http = meetingsHttp();
      http.on('POST /v1/speech/meetings/mtg-1/notes', (_, _) {
        notesCalls++;
        return notesReply;
      });
      api = MeetingsApi(
        apiBase: () => Uri.parse('https://api.example.com/'),
        authHeaders: () async => {'Authorization': 'Bearer at-1'},
        http: http.request,
        uploader: FakeUploader().call,
      );
    });

    tearDown(() => ctl.dispose());

    /// Requests other than loading the meeting and asking for notes.
    List<String> otherRoutes() => [
      for (final r in http.routesCalled)
        if (r != 'GET /v1/speech/meetings/mtg-1' &&
            r != 'POST /v1/speech/meetings/mtg-1/notes')
          r,
    ];

    test(
      'a meeting with notes is ready; one with an empty note is empty',
      () async {
        await make().load();
        expect(ctl.notesStatus, NotesStatus.ready);
        ctl.dispose();
        await make(note: emptyNoteJson()).load();
        expect(ctl.notesStatus, NotesStatus.empty);
        expect(ctl.notesFailureReason, isNull);
      },
    );

    test('a meeting still processing has notes pending in the cloud', () async {
      http.on(
        'GET /v1/speech/meetings/mtg-1',
        (_, _) => FakeAudarHttp.ok(meetingJson('mtg-1', status: 'summarising')),
      );
      ctl = MeetingDetailController(
        api: api,
        id: 'mtg-1',
        poll: const Duration(hours: 1),
      );
      await ctl.load();
      expect(ctl.notesStatus, NotesStatus.processing);
    });

    test('regenerating an empty note can come back empty again', () async {
      notesReply = FakeAudarHttp.ok(emptyNoteJson(version: 2));
      await make(note: emptyNoteJson()).load();
      expect(await ctl.generateNotes(), NotesResult.empty);
      expect(ctl.notesStatus, NotesStatus.empty);
      expect(ctl.detail!.note!.version, 2);
    });

    test(
      'a failed request with a server reason is failed and keeps the reason',
      () async {
        notesReply = FakeAudarHttp.fail(503, 'Notes model is overloaded');
        await make(note: emptyNoteJson()).load();
        expect(await ctl.generateNotes(), NotesResult.failed);
        expect(ctl.notesStatus, NotesStatus.failed);
        expect(ctl.notesFailureReason, 'Notes model is overloaded');
        expect(ctl.notesFailureOffline, isFalse);
        expect(
          ctl.detail!.segments,
          hasLength(2),
          reason: 'the transcript is untouched',
        );
      },
    );

    test(
      'a failed request without a reason is failed with no reason',
      () async {
        notesReply = FakeAudarHttp.fail(500, '');
        await make(withNote: false).load();
        await ctl.generateNotes();
        expect(ctl.notesStatus, NotesStatus.failed);
        expect(ctl.notesFailureReason, isNull);
        expect(ctl.notesFailureOffline, isFalse);
      },
    );

    test('no answer at all is reported as offline', () async {
      await make(note: emptyNoteJson()).load();
      http.networkError = const SocketException('Connection refused');
      await ctl.generateNotes();
      expect(ctl.notesStatus, NotesStatus.failed);
      expect(ctl.notesFailureOffline, isTrue);
      expect(ctl.notesFailureReason, isNull);
    });

    test('retry after a failure reruns only the notes request, once', () async {
      notesReply = FakeAudarHttp.fail(503, 'busy');
      await make(note: emptyNoteJson()).load();
      await ctl.generateNotes();
      expect(ctl.notesStatus, NotesStatus.failed);

      notesReply = FakeAudarHttp.ok(noteJson(version: 3));
      expect(await ctl.generateNotes(), NotesResult.ready);
      expect(ctl.notesStatus, NotesStatus.ready);
      expect(ctl.generateError, isNull);
      expect(notesCalls, 2, reason: 'the failed request and its retry');
      expect(
        otherRoutes(),
        isEmpty,
        reason: 'no new meeting, upload, start or delete',
      );
    });

    test('a second request while one runs is skipped', () async {
      await make(note: emptyNoteJson()).load();
      final first = ctl.generateNotes();
      expect(ctl.notesStatus, NotesStatus.generating);
      expect(await ctl.generateNotes(), NotesResult.skipped);
      await first;
      expect(notesCalls, 1);
    });

    test('an empty answer never replaces notes that have content', () async {
      notesReply = FakeAudarHttp.ok(emptyNoteJson(version: 2));
      await make().load();
      expect(await ctl.generateNotes(), NotesResult.empty);
      expect(ctl.notesStatus, NotesStatus.ready);
      expect(ctl.detail!.note!.version, 1);
      expect(ctl.detail!.note!.summaryMd, contains('Ship on'));
    });

    test(
      'a failure keeps notes that have content and the personal notes',
      () async {
        http.on(
          'GET /v1/speech/meetings/mtg-1',
          (_, _) => FakeAudarHttp.ok(
            meetingJson(
              'mtg-1',
              note: noteJson(),
              personalNotes: 'Remember the budget',
            ),
          ),
        );
        ctl = MeetingDetailController(api: api, id: 'mtg-1');
        await ctl.load();
        notesReply = FakeAudarHttp.fail(500, 'boom');
        await ctl.generateNotes();
        expect(ctl.notesStatus, NotesStatus.ready);
        expect(ctl.detail!.note!.version, 1);
        expect(ctl.detail!.personalNotes, 'Remember the budget');
      },
    );

    test(
      'an unsaved edit is saved before the notes are written again',
      () async {
        http.on(
          'PATCH /v1/speech/meetings/mtg-1/notes/1',
          (_, body) => FakeAudarHttp.ok(
            noteJson(md: (body as Map)['summary_md'] as String)
              ..['edited_by_user'] = true,
          ),
        );
        await make().load();
        ctl.editNote('## Mine\n\n- my edit');
        await ctl.generateNotes();
        final patch = http.routesCalled.indexOf(
          'PATCH /v1/speech/meetings/mtg-1/notes/1',
        );
        final post = http.routesCalled.indexOf(
          'POST /v1/speech/meetings/mtg-1/notes',
        );
        expect(patch, isNonNegative);
        expect(
          patch,
          lessThan(post),
          reason: 'the edit is stored as a version first',
        );
        expect(http.calls[patch].body, {'summary_md': '## Mine\n\n- my edit'});
      },
    );

    test(
      'an edit that cannot be saved stops the request and is kept',
      () async {
        http.on(
          'PATCH /v1/speech/meetings/mtg-1/notes/1',
          (_, _) => FakeAudarHttp.fail(500, 'nope'),
        );
        await make().load();
        ctl.editNote('my edit');
        expect(await ctl.generateNotes(), NotesResult.failed);
        expect(notesCalls, 0);
        expect(ctl.saveState, SaveState.failed);
        expect(
          ctl.notesStatus,
          NotesStatus.ready,
          reason: 'the original notes still show',
        );
      },
    );
  });
}
