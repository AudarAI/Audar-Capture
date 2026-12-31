import 'dart:async';
import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/platform/file_dialogs.dart';
import 'package:audar/platform/global_hotkeys.dart';
import 'package:audar/platform/platform_services.dart' show DeepLinks;
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart'
    show AudarHttpResponse;
import 'package:audar/ui/audar_app.dart';
import 'package:audar/ui/meetings/detail_view.dart';
import 'package:audar/ui/theme/audar_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

/// No deep links (the plugin has no test implementation).
class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

class _Dialogs implements FileDialogs {
  String? suggested;
  @override
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  }) async => null;
  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? title,
  }) async {
    suggested = suggestedName;
    return null; // the dialog is cancelled: nothing is written
  }
}

/// A long transcript (one turn a minute) so it can scroll.
List<Map<String, Object?>> longTranscript() => [
  for (var i = 0; i < 40; i++)
    {
      'idx': i,
      'speaker': 'SPEAKER_0${i % 2}',
      'start_ms': i * 60000,
      'end_ms': i * 60000 + 5000,
      'text': 'Line $i of the synthetic meeting about the release.',
    },
];

/// The note #28 reports: every content field empty.
Map<String, Object?> emptyNoteJson({int version = 1}) => {
  'version': version,
  'overview': '',
  'key_points': [],
  'next_steps': null,
  'summary_md': '',
  'decisions': [],
  'action_items': [],
  'notes_language': 'en',
  'edited_by_user': false,
};

const wide = Size(1400, 900);
const narrow = Size(760, 900);

void main() {
  late FakeAudarHttp http;
  late _Dialogs dialogs;
  late Map<String, Object?>? note;
  late int notesCalls;
  late AudarHttpResponse Function() notesReply;

  setUp(() {
    dialogs = _Dialogs();
    note = noteJson();
    notesCalls = 0;
    notesReply = () => FakeAudarHttp.ok(noteJson(version: 2));
    http = meetingsHttp();
    http
      ..on(
        'GET /v1/speech/meetings/mtg-1',
        (_, _) => FakeAudarHttp.ok(
          meetingJson(
            'mtg-1',
            note: note,
            segments: longTranscript(),
            personalNotes: 'Remember the budget',
          ),
        ),
      )
      ..on('POST /v1/speech/meetings/mtg-1/notes', (_, _) {
        notesCalls++;
        return notesReply();
      });
  });

  Future<void> steps(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpDetail(
    WidgetTester tester, {
    Size size = wide,
    TextDirection dir = TextDirection.ltr,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = MeetingsApi(
      apiBase: () => Uri.parse('https://api.example.com/'),
      authHeaders: () async => {'Authorization': 'Bearer at-1'},
      http: http.request,
      uploader: FakeUploader().call,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: audarTheme(brightness),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: dir, child: child!),
        ),
        home: Scaffold(
          body: MeetingDetailView(
            api: api,
            id: 'mtg-1',
            fileDialogs: dialogs,
            onBack: () {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    await steps(tester, 4);
  }

  Finder transcriptScrollable() => find
      .descendant(
        of: find.byKey(const Key('meeting-transcript-pane')),
        matching: find.byType(Scrollable),
      )
      .first;

  double transcriptOffset(WidgetTester tester) =>
      tester.state<ScrollableState>(transcriptScrollable()).position.pixels;

  void scrollTranscriptTo(WidgetTester tester, double px) =>
      tester.state<ScrollableState>(transcriptScrollable()).position.jumpTo(px);

  /// The first turn's time, as the transcript shows it.
  String firstTurnTime() =>
      DateFormat.jm('en')
          .format(DateTime.parse('2026-10-22T09:30:00Z').toLocal());

  bool sideBySide() => find
      .byKey(const Key('meeting-detail-side-by-side'))
      .evaluate()
      .isNotEmpty;

  Future<void> showTab(WidgetTester tester, String label) async {
    if (sideBySide()) return;
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('meeting-detail-tabs')),
        matching: find.text(label),
      ),
    );
    await steps(tester, 4);
  }

  /// Opens Export → Transcript → TXT and checks the save panel was reached.
  Future<void> exportTranscript(WidgetTester tester) async {
    dialogs.suggested = null;
    await tester.tap(find.byKey(const Key('meeting-export')));
    await steps(tester);
    await tester.tap(find.byKey(const Key('export-transcript')));
    await steps(tester);
    await tester.tap(find.byKey(const Key('export-go')));
    await steps(tester);
    expect(
      dialogs.suggested,
      'Weekly sync-transcript.txt',
      reason: 'transcript export reached the save panel',
    );
  }

  /// Transcript export and the timestamped transcript (at the place the user
  /// left it) are both usable right now.
  Future<void> expectTranscriptUsable(WidgetTester tester, {double? at}) async {
    await showTab(tester, 'Transcript');
    if (at != null) {
      expect(
        transcriptOffset(tester),
        at,
        reason: 'the transcript kept its place',
      );
    } else {
      expect(
        find
            .text('Line 0 of the synthetic meeting about the release.')
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        find.text(firstTurnTime()).hitTestable(),
        findsWidgets,
        reason: 'turn timestamps',
      );
    }
    await exportTranscript(tester);
  }

  for (final layout in [wide, narrow]) {
    final name = layout == wide ? 'wide' : 'narrow';

    testWidgets(
      '$name: success shows the notes beside or behind the transcript',
      (tester) async {
        await pumpDetail(tester, size: layout);
        expect(sideBySide(), layout == wide);
        expect(
          find.byKey(const Key('meeting-detail-tabs')),
          layout == wide ? findsNothing : findsOneWidget,
        );
        await showTab(tester, 'Notes');
        expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
        expect(
          find.byKey(const Key('meeting-notes-cloud')),
          findsOneWidget,
          reason: 'labelled as cloud notes',
        );
        expect(find.byKey(const Key('meeting-notes-empty')), findsNothing);
        expect(find.byKey(const Key('meeting-notes-failed')), findsNothing);
        await expectTranscriptUsable(tester);
        if (layout == wide) {
          expect(
            find.byKey(const Key('meeting-summary')),
            findsOneWidget,
            reason: 'both at once',
          );
        }
      },
    );

    testWidgets('$name: an empty note says so and offers Regenerate', (
      tester,
    ) async {
      note = emptyNoteJson();
      await pumpDetail(tester, size: layout);
      await showTab(tester, 'Notes');
      expect(find.byKey(const Key('meeting-notes-empty')), findsOneWidget);
      expect(
        find.text("Notes couldn't be generated from this transcript"),
        findsOneWidget,
      );
      expect(find.byKey(const Key('meeting-notes-regenerate')), findsOneWidget);
      expect(find.byKey(const Key('meeting-notes-failed')), findsNothing);
      expect(find.byKey(const Key('meeting-summary')), findsNothing);
      expect(
        find.text('Remember the budget'),
        findsOneWidget,
        reason: 'personal notes stay',
      );
      await expectTranscriptUsable(tester);

      // Regenerate: one notes request; the notes appear.
      await showTab(tester, 'Notes');
      await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
      await steps(tester);
      expect(notesCalls, 1);
      expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
      expect(find.byKey(const Key('meeting-notes-empty')), findsNothing);
    });

    testWidgets(
      '$name: a failed request gives the reason and Retry; export and timestamps survive',
      (tester) async {
        note = emptyNoteJson();
        await pumpDetail(tester, size: layout);
        await showTab(tester, 'Transcript');
        scrollTranscriptTo(tester, 900);
        await tester.pump();

        // The request fails (held first, to check the transcript while it runs).
        notesReply = () => FakeAudarHttp.fail(503, 'Notes model is overloaded');
        http.gate = Completer<void>();
        await showTab(tester, 'Notes');
        await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
        await steps(tester, 2);
        expect(find.byKey(const Key('meeting-generating')), findsOneWidget);
        expect(
          find.textContaining('Audar Cloud is writing notes'),
          findsOneWidget,
        );
        await expectTranscriptUsable(tester, at: 900);
        http.gate!.complete();
        http.gate = null;
        await steps(tester);

        await showTab(tester, 'Notes');
        expect(find.byKey(const Key('meeting-notes-failed')), findsOneWidget);
        expect(find.byKey(const Key('meeting-notes-empty')), findsNothing);
        expect(
          find.textContaining('Audar Cloud said: Notes model is overloaded'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('meeting-notes-retry')), findsOneWidget);
        await expectTranscriptUsable(tester, at: 900);

        // Retry succeeds: only the notes endpoint, once more.
        notesReply = () => FakeAudarHttp.ok(noteJson(version: 3));
        await showTab(tester, 'Notes');
        await tester.tap(find.byKey(const Key('meeting-notes-retry')));
        await steps(tester);
        expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
        expect(find.byKey(const Key('meeting-notes-failed')), findsNothing);
        expect(notesCalls, 2);
        expect(
          http.routesCalled.where(
            (r) =>
                r != 'GET /v1/speech/meetings/mtg-1' &&
                r != 'POST /v1/speech/meetings/mtg-1/notes',
          ),
          isEmpty,
          reason: 'no upload, new meeting or pipeline restart',
        );
        await expectTranscriptUsable(tester, at: 900);
      },
    );
  }

  testWidgets(
    'a failure without a server reason says the notes could not be generated',
    (tester) async {
      note = emptyNoteJson();
      notesReply = () => FakeAudarHttp.fail(500, '');
      await pumpDetail(tester);
      await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
      await steps(tester);
      expect(find.byKey(const Key('meeting-notes-failed')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('meeting-notes-failed-message')))
            .data,
        "Audar Cloud couldn't generate notes this time.\nYour transcript is saved and can still be exported.",
      );
    },
  );

  testWidgets(
    'a failure with no answer says Audar Cloud could not be reached',
    (tester) async {
      note = emptyNoteJson();
      await pumpDetail(tester);
      http.networkError = const SocketException('Connection refused');
      await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
      await steps(tester);
      expect(find.textContaining("Couldn't reach Audar Cloud"), findsOneWidget);
      expect(find.byKey(const Key('meeting-notes-retry')), findsOneWidget);
    },
  );

  testWidgets('switching tabs keeps the transcript where it was', (
    tester,
  ) async {
    await pumpDetail(tester, size: narrow);
    await showTab(tester, 'Transcript');
    scrollTranscriptTo(tester, 600);
    await showTab(tester, 'Notes');
    await showTab(tester, 'Transcript');
    expect(transcriptOffset(tester), 600);
  });

  testWidgets('the Transcript and Notes tabs work from the keyboard', (
    tester,
  ) async {
    await pumpDetail(tester, size: narrow);
    expect(
      find.byKey(const Key('meeting-summary')),
      findsOneWidget,
      reason: 'opens on the notes',
    );
    // Back, then the first tab (Transcript).
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await steps(tester, 4);
    expect(
      find.text('Line 0 of the synthetic meeting about the release.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('meeting-summary')), findsNothing);
  });

  testWidgets(
    'a regenerate that comes back empty keeps the notes the user had',
    (tester) async {
      notesReply = () => FakeAudarHttp.ok(emptyNoteJson(version: 2));
      await pumpDetail(tester);
      await tester.tap(find.byKey(const Key('meeting-detail-menu')));
      await steps(tester);
      await tester.tap(find.text('Regenerate notes'));
      await steps(tester);
      expect(notesCalls, 1);
      expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
      expect(
        find.text(
          'Audar Cloud returned no notes. Your current notes are unchanged.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    },
  );

  testWidgets('notes without summary_md show their structured content', (
    tester,
  ) async {
    note = {
      ...emptyNoteJson(),
      'decisions': ['Ship on Friday'],
    };
    await pumpDetail(tester);
    expect(find.byKey(const Key('meeting-notes-empty')), findsNothing);
    expect(find.text('Decisions'), findsOneWidget);
    expect(find.textContaining('Ship on Friday'), findsOneWidget);
  });

  testWidgets('state changes are announced through a live region', (
    tester,
  ) async {
    note = emptyNoteJson();
    notesReply = () => FakeAudarHttp.fail(503, 'busy');
    final handle = tester.ensureSemantics();
    await pumpDetail(tester);
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(
          RegExp("^Notes couldn't be generated from this transcript"),
        ),
      ),
      isSemantics(isLiveRegion: true),
    );
    await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
    await steps(tester);
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(RegExp("^Couldn't generate notes")),
      ),
      isSemantics(isLiveRegion: true),
    );
    expect(
      find.bySemanticsLabel(RegExp("^Notes couldn't be generated")),
      findsNothing,
    );
    handle.dispose();
  });

  for (final (label, size) in [
    ('narrow', narrow),
    ('wide', const Size(2400, 1000)),
  ]) {
    for (final state in ['success', 'empty', 'failed']) {
      testWidgets(
        'RTL at 200% text, $label, $state: no overflow, actions reachable',
        (tester) async {
          if (state != 'success') note = emptyNoteJson();
          notesReply = () =>
              FakeAudarHttp.fail(500, 'Internal error: ${'x' * 300}');
          await pumpDetail(
            tester,
            size: size,
            dir: TextDirection.rtl,
            textScale: 2,
            brightness: Brightness.dark,
          );
          expect(sideBySide(), label == 'wide');
          await showTab(tester, 'Notes');
          if (state == 'failed') {
            await tester.ensureVisible(
              find.byKey(const Key('meeting-notes-regenerate')),
            );
            await tester.pump();
            await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
            await steps(tester);
            expect(
              find.byKey(const Key('meeting-notes-failed')),
              findsOneWidget,
            );
            await tester.ensureVisible(
              find.byKey(const Key('meeting-notes-retry')),
            );
            await tester.pump();
            expect(
              find.byKey(const Key('meeting-notes-retry')).hitTestable(),
              findsOneWidget,
            );
          }
          if (state == 'empty') {
            await tester.ensureVisible(
              find.byKey(const Key('meeting-notes-regenerate')),
            );
            await tester.pump();
            expect(
              find.byKey(const Key('meeting-notes-regenerate')).hitTestable(),
              findsOneWidget,
            );
          }
          if (state == 'success') {
            expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          await expectTranscriptUsable(tester);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  group('with the whole app', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('audar-mn-states-'));
    tearDown(() => deleteTempDir(dir));

    testWidgets(
      'a recording that starts while notes are retried keeps going; nothing is uploaded',
      (tester) async {
        note = emptyNoteJson();
        http.on(
          'GET /v1/speech/meetings',
          (_, _) => FakeAudarHttp.ok({
            'meetings': [meetingJson('mtg-1')..remove('segments')],
            'total': 1,
          }),
        );
        final detect = FakeDetectPlatform();
        final mic = FakeCapture();
        final uploader = FakeUploader();
        final server = FakeAudarServer();
        scriptLiveServer(server);
        final s = AppServices.create(
          backend: MemoryConfigBackend({...signedInAudarConfig()}),
          audarHttp: http.request,
          audarConnector: server.connect,
          deepLinks: _NoLinks(),
          nativeHotkeys: const NoGlobalHotkeys(),
          capture: FakeCapture(),
          meetingCapture: mic,
          meetingUploader: uploader.call,
          meetingsDir: dir,
          meetingDetect: detect,
          fileDialogs: dialogs,
          platform: HotkeyPlatform.mac,
          systemLocale: 'en_US',
          clock: () => tester.binding.clock.now(),
        );
        tester.view.physicalSize = wide;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(AudarApp(services: s));
        await tester.tap(find.text('Meeting Notes').first);
        await steps(tester, 2);
        await tester.tap(find.text('Weekly sync'));
        await steps(tester, 4);
        expect(find.byKey(const Key('meeting-notes-empty')), findsOneWidget);

        // The notes request is in flight when a meeting starts recording.
        http.gate = Completer<void>();
        await tester.tap(find.byKey(const Key('meeting-notes-regenerate')));
        await steps(tester, 2);
        detect.report([(bundleId: 'us.zoom.xos', name: 'zoom.us', pid: 42)]);
        await tester.pump(const Duration(seconds: 5));
        detect.start_.add(null);
        for (
          var i = 0;
          i < 1000 &&
              (mic.ctl == null ||
                  find.byKey(const Key('meeting-timer')).evaluate().isEmpty);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(s.meetingRecorder.isActive, isTrue);
        http.gate!.complete();
        http.gate = null;
        await steps(tester);

        expect(
          s.meetingRecorder.isActive,
          isTrue,
          reason: 'the notes answer does not touch the recording',
        );
        expect(find.byKey(const Key('meeting-timer')), findsOneWidget);
        expect(notesCalls, 1);
        expect(uploader.uploads, isEmpty);
        expect(
          http.routesCalled.where(
            (r) => r == 'POST /v1/speech/meetings' || r.endsWith('/start'),
          ),
          isEmpty,
        );

        await tester.runAsync(() => s.meetingRecorder.discard());
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpWidget(const SizedBox());
        s.settings.store.flush();
        await tester.pump(const Duration(seconds: 2));
      },
    );
  });
}
