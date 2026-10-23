import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// One sentence in the floating subtitles.
typedef SubtitleLine = ({String original, String translation});

/// Everything the floating subtitle window draws, already localised.
typedef SubtitleState = ({
  List<SubtitleLine> lines,

  /// Sentence being spoken (original language).
  String partial,
  bool paused,
  int elapsedSeconds,

  /// Relative to the standard size (original `transcriptFontScale`).
  double fontScale,
  bool showOriginal,
  bool showTranslation,
  String emptyHint,
  String pauseLabel,
  String resumeLabel,
  String endLabel,
  String openAppLabel,
});

enum SubtitleAction { pause, end, openApp, close }

/// The original's floating subtitle window: a translucent strip above every
/// app showing the latest sentences, with pause, end, open app and close.
abstract interface class SubtitlePanel {
  /// Whether this platform can float a window over other apps.
  bool get supported;

  /// Shows the panel or updates it.
  Future<void> show(SubtitleState state);
  Future<void> hide();
  Stream<SubtitleAction> get actions;
}

/// `speakly/live_translate/subtitle` (macos/Runner/SubtitleChannel.swift).
class NativeSubtitlePanel implements SubtitlePanel {
  NativeSubtitlePanel({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('speakly/live_translate/subtitle') {
    _channel.setMethodCallHandler((call) async {
      final a = switch (call.method) {
        'pause' => SubtitleAction.pause,
        'end' => SubtitleAction.end,
        'openApp' => SubtitleAction.openApp,
        'close' => SubtitleAction.close,
        _ => null,
      };
      if (a != null) _actions.add(a);
    });
  }

  static SubtitlePanel forCurrentPlatform() => Platform.isMacOS ? NativeSubtitlePanel() : const NoSubtitlePanel();

  final MethodChannel _channel;
  final _actions = StreamController<SubtitleAction>.broadcast();

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Runner without the channel.
    } on PlatformException {
      // Ignored: the in-app transcript keeps working.
    }
  }

  @override
  bool get supported => true;

  @override
  Future<void> show(SubtitleState s) => _call('show', {
        'lines': [for (final l in s.lines) {'original': l.original, 'translation': l.translation}],
        'partial': s.partial,
        'paused': s.paused,
        'elapsed': s.elapsedSeconds,
        'fontScale': s.fontScale,
        'showOriginal': s.showOriginal,
        'showTranslation': s.showTranslation,
        'emptyHint': s.emptyHint,
        'pauseLabel': s.pauseLabel,
        'resumeLabel': s.resumeLabel,
        'endLabel': s.endLabel,
        'openAppLabel': s.openAppLabel,
      });

  @override
  Future<void> hide() => _call('hide');

  @override
  Stream<SubtitleAction> get actions => _actions.stream;
}

class NoSubtitlePanel implements SubtitlePanel {
  const NoSubtitlePanel();
  @override
  bool get supported => false;
  @override
  Future<void> show(SubtitleState state) async {}
  @override
  Future<void> hide() async {}
  @override
  Stream<SubtitleAction> get actions => const Stream.empty();
}
