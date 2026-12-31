import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/clipboard/monitor_logic.dart';

/// A clipboard write: whether it happened and the change count right after
/// it (null when unknown).
typedef ClipboardWriteResult = ({bool success, int? changeCount});

/// The system clipboard as the clipboard manager sees it (change count,
/// multi-format read and write, frontmost app).
abstract interface class ClipboardSource {
  /// Whether images, rich text and files can be read and written (the
  /// macOS pasteboard); otherwise only plain text.
  bool get richFormats;

  /// Increments on every clipboard change.
  Future<int> changeCount();

  /// The current content, or null when the read failed.
  Future<ClipboardReadResult?> read();

  /// Name of the frontmost app (where a copy came from).
  Future<String?> frontmostAppName();

  Future<ClipboardWriteResult> writeText(String text);

  /// Writes [formats] as one item, or [filePaths] as file URLs.
  Future<ClipboardWriteResult> writeFormats(
    List<ClipRepresentation> formats, {
    List<String> filePaths = const [],
  });
}

/// `audar/clipboard` (macos/Runner/ClipboardChannel.swift).
class NativeClipboardSource implements ClipboardSource {
  NativeClipboardSource({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/clipboard');

  /// The pasteboard channel only exists in the macOS runner.
  static ClipboardSource forCurrentPlatform() =>
      Platform.isMacOS ? NativeClipboardSource() : FlutterTextClipboard();

  final MethodChannel _channel;

  Future<Map<String, Object?>?> _call(String method, [Object? args]) async {
    try {
      return await _channel.invokeMapMethod<String, Object?>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  bool get richFormats => true;

  @override
  Future<int> changeCount() async =>
      ((await _call('changeCount'))?['changeCount'] as num?)?.toInt() ?? 0;

  @override
  Future<ClipboardReadResult?> read() async {
    final m = await _call('read');
    if (m == null) return null;
    Uint8List? bytes(Object? v) => v is Uint8List ? v : null;
    return ClipboardReadResult(
      changeCount: (m['changeCount'] as num?)?.toInt() ?? 0,
      kind: m['kind'] as String? ?? 'unreadable',
      text: m['text'] as String?,
      html: m['html'] as String?,
      filePaths: (m['filePaths'] as List?)?.whereType<String>().toList(),
      imagePng: bytes(m['imagePng']),
      formats: [
        for (final f in (m['formats'] as List? ?? const []))
          if (f is Map && f['format'] is String && f['data'] is Uint8List)
            ClipRepresentation(f['format'] as String, f['data'] as Uint8List),
      ],
      transientFailure: m['transientFailure'] == true,
    );
  }

  @override
  Future<String?> frontmostAppName() async =>
      (await _call('frontmostApp'))?['name'] as String?;

  ClipboardWriteResult _written(Map<String, Object?>? m) => (
    success: m?['success'] == true,
    changeCount: (m?['changeCount'] as num?)?.toInt(),
  );

  @override
  Future<ClipboardWriteResult> writeText(String text) async =>
      _written(await _call('writeText', {'text': text}));

  @override
  Future<ClipboardWriteResult> writeFormats(
    List<ClipRepresentation> formats, {
    List<String> filePaths = const [],
  }) async => _written(
    await _call('writeFormats', {
      'formats': [
        for (final f in formats) {'format': f.format, 'data': f.data},
      ],
      'filePaths': filePaths,
    }),
  );
}

/// Plain text through Flutter's clipboard (Windows, Linux, tests). There is
/// no change counter, so one is kept here: it moves whenever the text read
/// differs from the last one seen, or we write.
class FlutterTextClipboard implements ClipboardSource {
  int _count = 0;
  String? _last;

  Future<String?> _text() async {
    try {
      return (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      return null;
    }
  }

  @override
  bool get richFormats => false;

  @override
  Future<int> changeCount() async {
    final t = await _text();
    if (t != _last) {
      _last = t;
      _count++;
    }
    return _count;
  }

  @override
  Future<ClipboardReadResult?> read() async {
    final t = await _text();
    return ClipboardReadResult(
      changeCount: _count,
      kind: t == null || t.isEmpty ? 'empty' : 'text',
      text: t,
    );
  }

  @override
  Future<String?> frontmostAppName() async => null;

  @override
  Future<ClipboardWriteResult> writeText(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      return (success: false, changeCount: null);
    }
    // Counted as a change so the monitor sees (and skips) our own write.
    _last = text;
    return (success: true, changeCount: ++_count);
  }

  @override
  Future<ClipboardWriteResult> writeFormats(
    List<ClipRepresentation> formats, {
    List<String> filePaths = const [],
  }) async {
    for (final f in formats) {
      if (f.format == 'public.utf8-plain-text' || f.format == 'text/plain') {
        return writeText(utf8.decode(f.data, allowMalformed: true));
      }
    }
    return filePaths.isEmpty
        ? (success: false, changeCount: null)
        : writeText(filePaths.join('\n'));
  }
}

/// One card of the floating panel, already formatted.
typedef PanelClip = ({
  int id,
  String type,
  String typeLabel,
  String text,
  List<String> files,
  String? imagePath,
  bool pinned,
  String meta,
});

/// The panel's localised strings.
typedef PanelTexts = Map<String, String>;

/// What the panel shows: the filtered clips plus its search/filter state.
typedef PanelState = ({
  List<PanelClip> clips,
  String query,
  String? filter,
  String footer,

  /// Clear All is offered (no search or filter narrowing the list).
  bool canClear,
  PanelTexts texts,
});

sealed class PanelEvent {
  const PanelEvent();
}

class PanelQuery extends PanelEvent {
  const PanelQuery(this.query);
  final String query;
}

class PanelFilter extends PanelEvent {
  const PanelFilter(this.filter);
  final String? filter;
}

/// A clip action: `paste`, `pastePlain`, `copy`, `pin`, `delete`, or for
/// file clips `open` / `reveal` (Show in Finder).
class PanelClipAction extends PanelEvent {
  const PanelClipAction(this.action, this.id);
  final String action;
  final int id;
}

/// `clearHistory`, `openApp`, `hover` (the pointer entered the panel) or
/// `hidden`.
class PanelSignal extends PanelEvent {
  const PanelSignal(this.name);
  final String name;
}

/// The bottom-docked clipboard history panel: a non-activating
/// strip over every app that takes the keyboard while shown, remembers the
/// app that was frontmost when it opened, and pastes there.
abstract interface class ClipboardPanel {
  bool get supported;

  /// Shows the panel (remembering the frontmost app first) or re-renders it.
  /// [focus] false (show-on-copy) leaves the keyboard with the current app.
  Future<void> show(PanelState state, {bool focus = true});

  /// Re-renders while visible.
  Future<void> update(PanelState state);
  Future<void> hide();

  /// A short message at the bottom of the panel.
  Future<void> toast(String text);

  /// Hides the panel, brings back the app it opened over and presses Cmd+V.
  Future<bool> pasteToTarget();
  Stream<PanelEvent> get events;
}

/// `audar/clipboard/panel` (macos/Runner/ClipboardPanel.swift).
class NativeClipboardPanel implements ClipboardPanel {
  NativeClipboardPanel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/clipboard/panel') {
    _channel.setMethodCallHandler((call) async {
      final m = (call.arguments as Map?)?.cast<String, Object?>() ?? const {};
      final id = (m['id'] as num?)?.toInt();
      final e = switch (call.method) {
        'query' => PanelQuery(m['query'] as String? ?? ''),
        'filter' => PanelFilter(m['filter'] as String?),
        'paste' ||
        'pastePlain' ||
        'copy' ||
        'pin' ||
        'delete' ||
        'open' ||
        'reveal' when id != null => PanelClipAction(call.method, id),
        'clearHistory' ||
        'openApp' ||
        'hover' ||
        'hidden' => PanelSignal(call.method),
        _ => null,
      };
      if (e != null) _events.add(e);
    });
  }

  static ClipboardPanel forCurrentPlatform() =>
      Platform.isMacOS ? NativeClipboardPanel() : const NoClipboardPanel();

  final MethodChannel _channel;
  final _events = StreamController<PanelEvent>.broadcast();

  Future<Object?> _call(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Map<String, Object?> _encode(PanelState s) => {
    'clips': [
      for (final c in s.clips)
        {
          'id': c.id,
          'type': c.type,
          'typeLabel': c.typeLabel,
          'text': c.text,
          'files': c.files,
          'image': c.imagePath,
          'pinned': c.pinned,
          'meta': c.meta,
        },
    ],
    'query': s.query,
    'filter': s.filter,
    'footer': s.footer,
    'canClear': s.canClear,
    'texts': s.texts,
  };

  @override
  bool get supported => true;

  @override
  Future<void> show(PanelState state, {bool focus = true}) =>
      _call('show', {..._encode(state), 'focus': focus});

  @override
  Future<void> update(PanelState state) => _call('update', _encode(state));

  @override
  Future<void> hide() => _call('hide');

  @override
  Future<void> toast(String text) => _call('toast', {'text': text});

  @override
  Future<bool> pasteToTarget() async =>
      (await _call('pasteToTarget') as Map?)?['success'] == true;

  @override
  Stream<PanelEvent> get events => _events.stream;
}

class NoClipboardPanel implements ClipboardPanel {
  const NoClipboardPanel();
  @override
  bool get supported => false;
  @override
  Future<void> show(PanelState state, {bool focus = true}) async {}
  @override
  Future<void> update(PanelState state) async {}
  @override
  Future<void> hide() async {}
  @override
  Future<void> toast(String text) async {}
  @override
  Future<bool> pasteToTarget() async => false;
  @override
  Stream<PanelEvent> get events => const Stream.empty();
}
