import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:audar/core/clipboard/clip_list.dart';
import 'package:audar/core/clipboard/monitor_logic.dart';
import 'package:audar/platform/clipboard_native.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/screen_capture_native.dart';
import 'package:audar/services/clipboard/clipboard_manager.dart';

/// A pasteboard: [copy] is the user copying in [app]; writes from the
/// manager are recorded in [writes] and become the content.
class FakeClipboard implements ClipboardSource {
  int count = 0;
  ClipboardReadResult? content;
  String? app = 'Notes';
  final writes = <Object>[];
  bool failWrites = false;

  @override
  bool richFormats = true;

  void copy(
    String kind, {
    String? text,
    String? html,
    List<String>? files,
    Uint8List? png,
    String? from,
    List<ClipRepresentation> formats = const [],
  }) {
    count++;
    if (from != null) app = from;
    content = ClipboardReadResult(
      changeCount: count,
      kind: kind,
      text: text,
      html: html,
      filePaths: files,
      imagePng: png,
      formats: formats,
    );
  }

  void copyText(String text, {String? from}) =>
      copy('text', text: text, from: from);

  @override
  Future<int> changeCount() async => count;

  @override
  Future<ClipboardReadResult?> read() async => content;

  @override
  Future<String?> frontmostAppName() async => app;

  ClipboardWriteResult _write(Object what, ClipboardReadResult result) {
    if (failWrites) return (success: false, changeCount: null);
    writes.add(what);
    count++;
    content = ClipboardReadResult(
      changeCount: count,
      kind: result.kind,
      text: result.text,
      html: result.html,
      filePaths: result.filePaths,
      imagePng: result.imagePng,
      formats: result.formats,
    );
    return (success: true, changeCount: count);
  }

  @override
  Future<ClipboardWriteResult> writeText(String text) async => _write(
    'text:$text',
    ClipboardReadResult(changeCount: 0, kind: 'text', text: text),
  );

  @override
  Future<ClipboardWriteResult> writeFormats(
    List<ClipRepresentation> formats, {
    List<String> filePaths = const [],
  }) async => filePaths.isNotEmpty
      ? _write(
          'files:${filePaths.join(',')}',
          ClipboardReadResult(
            changeCount: 0,
            kind: 'file_path',
            filePaths: filePaths,
          ),
        )
      : _write(
          'formats:${formats.map((f) => f.format).join(',')}',
          ClipboardReadResult(
            changeCount: 0,
            kind: formats.any((f) => f.format == 'public.png')
                ? 'image'
                : 'text',
            imagePng: formats
                .where((f) => f.format == 'public.png')
                .firstOrNull
                ?.data,
            text: 'x',
            formats: formats,
          ),
        );
}

class FakeClipboardPanel implements ClipboardPanel {
  final calls = <String>[];
  final states = <PanelState>[];
  final toasts = <String>[];
  bool visible = false;
  bool lastFocus = true;
  bool pasteResult = true;
  final _events = StreamController<PanelEvent>.broadcast(sync: true);

  PanelState get state => states.last;
  void emit(PanelEvent e) => _events.add(e);

  @override
  bool get supported => true;

  @override
  Future<void> show(PanelState state, {bool focus = true}) async {
    calls.add('show');
    visible = true;
    lastFocus = focus;
    states.add(state);
  }

  @override
  Future<void> update(PanelState state) async {
    calls.add('update');
    states.add(state);
  }

  @override
  Future<void> hide() async {
    calls.add('hide');
    visible = false;
  }

  @override
  Future<void> toast(String text) async => toasts.add(text);

  @override
  Future<bool> pasteToTarget() async {
    calls.add('pasteToTarget');
    visible = false;
    return pasteResult;
  }

  @override
  Stream<PanelEvent> get events => _events.stream;
}

class FakeClipboardSettings extends ChangeNotifier
    implements ClipboardSettings {
  bool _enabled = true;
  int _max = defaultMaxClips;
  String _ignored = defaultIgnoredApps;
  bool _showOnCopy = false;

  @override
  bool get clipboardEnabled => _enabled;
  set clipboardEnabled(bool v) {
    _enabled = v;
    notifyListeners();
  }

  @override
  int get clipboardMaxClips => _max;
  set clipboardMaxClips(int v) {
    _max = v;
    notifyListeners();
  }

  @override
  String get clipboardIgnoredApps => _ignored;
  set clipboardIgnoredApps(String v) {
    _ignored = v;
    notifyListeners();
  }

  @override
  bool get clipboardShowOnCopy => _showOnCopy;
  set clipboardShowOnCopy(bool v) {
    _showOnCopy = v;
    notifyListeners();
  }
}

class PlainClipboardTexts implements ClipboardTexts {
  @override
  PanelTexts panel(String hotkey) => {'openHint': 'press $hotkey'};
  @override
  String footer(int count, int pinned, {required bool pinnedFilter}) =>
      '$count clips${pinned > 0 && !pinnedFilter ? ' · $pinned pinned' : ''}';
  @override
  String typeLabel(ClipMeta clip) => clip.contentType.wire;
  @override
  String metaLine(ClipMeta clip, DateTime now) => clip.sourceApp ?? '';
  @override
  String get pasteFailed => 'Paste failed';
  @override
  String get copied => 'Copied';
  @override
  String get copyFailed => 'Copy failed';
  @override
  String get pinFailed => 'Pin failed';
  @override
  String get openFailed => 'Open failed';
  @override
  CaptureTexts get scrollCapture => {'done': 'Done'};
  @override
  CaptureTexts get recording => {'stop': 'Stop'};
}

/// Each capture puts [nextImage] on [board] (as the native side writes the
/// clipboard) and answers [status].
class FakeScreenCapture implements ScreenCapture {
  FakeScreenCapture(this.board);
  final FakeClipboard board;
  CaptureStatus status = CaptureStatus.done;
  final calls = <(String, CaptureTexts?)>[];

  @override
  bool get supported => true;

  Future<CaptureStatus> _run(String method, [CaptureTexts? texts]) async {
    calls.add((method, texts));
    if (status == CaptureStatus.done) {
      board.copy(
        'image',
        png: Uint8List.fromList([137, 80, 78, 71, calls.length]),
      );
    }
    return status;
  }

  @override
  Future<CaptureStatus> screenshot() => _run('screenshot');
  @override
  Future<CaptureStatus> scrollCapture(CaptureTexts texts) =>
      _run('scrollCapture', texts);
  @override
  Future<CaptureStatus> recording(CaptureTexts texts) =>
      _run('recording', texts);
}

/// Records what was opened; [ok] is the answer.
class FakeFileOpener implements FileOpener {
  final calls = <String>[];
  bool ok = true;

  @override
  Future<bool> open(List<String> paths) async {
    calls.add('open:${paths.join(',')}');
    return ok;
  }

  @override
  Future<bool> reveal(List<String> paths) async {
    calls.add('reveal:${paths.join(',')}');
    return ok;
  }
}
