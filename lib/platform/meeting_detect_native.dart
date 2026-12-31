import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// An app (other than Audar) currently recording from the microphone.
typedef MicApp = ({String bundleId, String name, int pid});

/// Texts for the "Meeting Detected" popup, already localised.
typedef MeetingDetectTexts = ({
  String title,
  String startLabel,
  String subtitle,
  String closeLabel,
});

/// Texts for the end-of-meeting countdown card, already localised.
typedef MeetingEndTexts = ({
  String title,
  String subtitle,
  String stopLabel,
  String keepLabel,
  String snoozeTitle,
  List<({String label, int minutes})> snoozeOptions,
});

/// What the user did on the end-of-meeting card.
sealed class MeetingEndChoice {
  const MeetingEndChoice();
}

final class EndStopNow extends MeetingEndChoice {
  const EndStopNow();
}

final class EndKeepRecording extends MeetingEndChoice {
  const EndKeepRecording();
}

final class EndSnooze extends MeetingEndChoice {
  const EndSnooze(this.minutes);
  final int minutes;
}

final class EndHover extends MeetingEndChoice {
  const EndHover(this.hovered);
  final bool hovered;
}

/// Which apps hold the microphone, and the popup that offers to record.
abstract interface class MeetingDetectPlatform {
  /// Starts reporting [micApps]; false when the OS cannot tell (macOS < 14.2).
  Future<bool> start();
  Future<void> stop();

  /// The full set, sent whenever it changes.
  Stream<List<MicApp>> get micApps;

  Future<void> showPopup({
    required String appName,
    required String bundleId,
    required MeetingDetectTexts texts,
  });
  Future<void> hidePopup();

  /// "Start Recording" was clicked (the main window is already shown).
  Stream<void> get popupStart;

  /// Closed with × or by its 15 s countdown.
  Stream<void> get popupDismissed;

  /// Whether the cards above float over other apps (otherwise the recording
  /// screen shows the end reminder itself).
  bool get hasNativePopups;

  /// The floating end-of-meeting card,
  /// shown or updated with [seconds] left; Dart owns the countdown.
  Future<void> showEndReminder({
    required MeetingEndTexts texts,
    required int seconds,
  });
  Future<void> hideEndReminder();
  Stream<MeetingEndChoice> get endChoices;

  /// Brings Audar's window to the front (out of the tray if needed).
  Future<void> showMainWindow();
}

/// `audar/meetings/detect` (macos/Runner/MeetingDetectChannel.swift).
class NativeMeetingDetect implements MeetingDetectPlatform {
  NativeMeetingDetect({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/meetings/detect') {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'micApps':
          final raw = (call.arguments as Map?)?['apps'];
          _apps.add([
            if (raw is List)
              for (final a in raw)
                if (a is Map)
                  (
                    bundleId: a['bundleId'] as String? ?? '',
                    name: a['name'] as String? ?? '',
                    pid: (a['pid'] as num?)?.toInt() ?? 0,
                  ),
          ]);
        case 'popupStart':
          _start.add(null);
        case 'popupDismissed':
          _dismissed.add(null);
        case 'endStop':
          _end.add(const EndStopNow());
        case 'endKeep':
          _end.add(const EndKeepRecording());
        case 'endSnooze':
          _end.add(
            EndSnooze(
              ((call.arguments as Map?)?['minutes'] as num?)?.toInt() ?? 0,
            ),
          );
        case 'endHover':
          _end.add(EndHover((call.arguments as Map?)?['hovered'] == true));
      }
    });
  }

  static MeetingDetectPlatform forCurrentPlatform() =>
      Platform.isMacOS ? NativeMeetingDetect() : const NoMeetingDetect();

  final MethodChannel _channel;
  final _apps = StreamController<List<MicApp>>.broadcast();
  final _start = StreamController<void>.broadcast();
  final _dismissed = StreamController<void>.broadcast();
  final _end = StreamController<MeetingEndChoice>.broadcast();

  Future<Object?> _call(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> start() async {
    final r = await _call('start');
    return r is Map && r['supported'] == true;
  }

  @override
  Future<void> stop() => _call('stop');

  @override
  Stream<List<MicApp>> get micApps => _apps.stream;

  @override
  Future<void> showPopup({
    required String appName,
    required String bundleId,
    required MeetingDetectTexts texts,
  }) => _call('showPopup', {
    'appName': appName,
    'bundleId': bundleId,
    'title': texts.title,
    'startLabel': texts.startLabel,
    'subtitle': texts.subtitle,
    'closeLabel': texts.closeLabel,
  });

  @override
  Future<void> hidePopup() => _call('hidePopup');

  @override
  Stream<void> get popupStart => _start.stream;

  @override
  Stream<void> get popupDismissed => _dismissed.stream;

  @override
  bool get hasNativePopups => true;

  @override
  Future<void> showEndReminder({
    required MeetingEndTexts texts,
    required int seconds,
  }) => _call('showEndReminder', {
    'title': texts.title,
    'subtitle': texts.subtitle,
    'stopLabel': texts.stopLabel,
    'keepLabel': texts.keepLabel,
    'snoozeTitle': texts.snoozeTitle,
    'snoozeOptions': [
      for (final o in texts.snoozeOptions)
        {'label': o.label, 'minutes': o.minutes},
    ],
    'seconds': seconds,
  });

  @override
  Future<void> hideEndReminder() => _call('hideEndReminder');

  @override
  Stream<MeetingEndChoice> get endChoices => _end.stream;

  @override
  Future<void> showMainWindow() => _call('showMainWindow');
}

class NoMeetingDetect implements MeetingDetectPlatform {
  const NoMeetingDetect();
  @override
  Future<bool> start() async => false;
  @override
  Future<void> stop() async {}
  @override
  Stream<List<MicApp>> get micApps => const Stream.empty();
  @override
  Future<void> showPopup({
    required String appName,
    required String bundleId,
    required MeetingDetectTexts texts,
  }) async {}
  @override
  Future<void> hidePopup() async {}
  @override
  Stream<void> get popupStart => const Stream.empty();
  @override
  Stream<void> get popupDismissed => const Stream.empty();
  @override
  bool get hasNativePopups => false;
  @override
  Future<void> showEndReminder({
    required MeetingEndTexts texts,
    required int seconds,
  }) async {}
  @override
  Future<void> hideEndReminder() async {}
  @override
  Stream<MeetingEndChoice> get endChoices => const Stream.empty();
  @override
  Future<void> showMainWindow() async {}
}
