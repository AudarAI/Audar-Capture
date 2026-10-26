import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the menu bar menu shows, already localised (original `tray.*`
/// strings). The microphone list itself is enumerated natively when the menu
/// opens; only the selection travels from Dart.
@immutable
class TrayMenu {
  const TrayMenu({
    required this.show,
    required this.hide,
    required this.openSettings,
    required this.quit,
    required this.tooltip,
    required this.microphone,
    required this.micAutoDetect,
    required this.micDefault,
    required this.noMicDevices,
    required this.timeSaved,
    required this.wordCount,
    required this.version,
    required this.selectedMicrophone,
  });
  final String show, hide, openSettings, quit, tooltip;
  final String microphone, micAutoDetect, micDefault, noMicDevices;

  /// "Time Saved: N min", "Word Count: N words", "Version x.y.z".
  final String timeSaved, wordCount, version;

  /// `''` = auto-detect.
  final String selectedMicrophone;

  Map<String, Object?> toJson() => {
        'show': show,
        'hide': hide,
        'openSettings': openSettings,
        'quit': quit,
        'tooltip': tooltip,
        'microphone': microphone,
        'micAutoDetect': micAutoDetect,
        'micDefault': micDefault,
        'noMicDevices': noMicDevices,
        'timeSaved': timeSaved,
        'wordCount': wordCount,
        'version': version,
        'selectedMicrophone': selectedMicrophone,
      };

  @override
  bool operator ==(Object other) => other is TrayMenu && mapEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

/// Texts of the one-time "still running in the menu bar" hint.
class TrayHint {
  const TrayHint({
    required this.title,
    required this.description,
    required this.settingsHint,
    required this.openSettings,
    required this.dismiss,
  });
  final String title, description, settingsHint, openSettings, dismiss;

  Map<String, Object?> toJson() => {
        'title': title,
        'description': description,
        'settingsHint': settingsHint,
        'openSettings': openSettings,
        'dismiss': dismiss,
      };
}

/// A microphone picked in the tray; an empty [id] means auto-detect.
typedef TrayMicrophone = ({String id, String label});

/// The menu bar item (original `TrayManager`). Show/Hide and Quit are handled
/// natively; Dart supplies texts and state and reacts to the other items.
abstract interface class AppTray {
  Future<void> setMenu(TrayMenu menu);

  /// Switches the icon while dictation is listening or processing.
  Future<void> setRecording(bool recording);

  /// Whether the Dock icon disappears while the window is in the tray.
  Future<void> setAutoHideDockIcon(bool hide);

  /// Shows the hint bubble under the tray icon.
  Future<void> showHint(TrayHint hint);

  /// Brings the main window to the front (out of the tray if hidden).
  Future<void> showWindow();

  /// "Open Settings" was chosen; the window is already shown.
  Stream<void> get settingsRequests;

  Stream<TrayMicrophone> get microphoneSelections;

  /// The user closed or minimised the window into the tray.
  Stream<void> get hiddenToTray;
}

/// `speakly/tray` (macos/Runner/TrayController.swift).
class NativeAppTray implements AppTray {
  NativeAppTray({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('speakly/tray') {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'openSettings':
          _settings.add(null);
        case 'hiddenToTray':
          _hidden.add(null);
        case 'selectMicrophone':
          final m = (call.arguments as Map).cast<String, Object?>();
          _mics.add((id: m['id'] as String? ?? '', label: m['label'] as String? ?? ''));
      }
    });
  }

  static AppTray forCurrentPlatform() => Platform.isMacOS ? NativeAppTray() : const NoAppTray();

  final MethodChannel _channel;
  final _settings = StreamController<void>.broadcast();
  final _hidden = StreamController<void>.broadcast();
  final _mics = StreamController<TrayMicrophone>.broadcast();

  Future<void> _call(String method, Object? args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // No tray in this runner.
    } on PlatformException {
      // Ignored like the other native panels.
    }
  }

  @override
  Future<void> setMenu(TrayMenu menu) => _call('setMenu', menu.toJson());

  @override
  Future<void> setRecording(bool recording) => _call('setRecording', {'recording': recording});

  @override
  Future<void> setAutoHideDockIcon(bool hide) => _call('setOptions', {'autoHideDockIcon': hide});

  @override
  Future<void> showHint(TrayHint hint) => _call('showHint', hint.toJson());

  @override
  Future<void> showWindow() => _call('showWindow', null);

  @override
  Stream<void> get settingsRequests => _settings.stream;

  @override
  Stream<TrayMicrophone> get microphoneSelections => _mics.stream;

  @override
  Stream<void> get hiddenToTray => _hidden.stream;
}

class NoAppTray implements AppTray {
  const NoAppTray();
  @override
  Future<void> setMenu(TrayMenu menu) async {}
  @override
  Future<void> setRecording(bool recording) async {}
  @override
  Future<void> setAutoHideDockIcon(bool hide) async {}
  @override
  Future<void> showHint(TrayHint hint) async {}
  @override
  Future<void> showWindow() async {}
  @override
  Stream<void> get settingsRequests => const Stream.empty();
  @override
  Stream<TrayMicrophone> get microphoneSelections => const Stream.empty();
  @override
  Stream<void> get hiddenToTray => const Stream.empty();
}
