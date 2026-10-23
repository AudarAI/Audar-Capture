import 'dart:async';

import '../../platform/meeting_detect_native.dart';
import 'meeting_recorder.dart';

/// Shows the recorder's end reminder as the floating card (original
/// `MeetingEndReminderWindow`, top-right, visible over the meeting app) and
/// routes its buttons back. Stop now — and a countdown that runs out — also
/// bring Speakly's window forward, as in the original.
class MeetingEndPresenter {
  MeetingEndPresenter({required this.platform, required this.recorder, required this.texts}) {
    recorder.addListener(_sync);
    _subs
      ..add(platform.endChoices.listen(_onChoice))
      ..add(recorder.autoStopped.listen((_) => unawaited(platform.showMainWindow())));
  }

  final MeetingDetectPlatform platform;
  final MeetingRecorder recorder;
  final MeetingEndTexts Function() texts;
  final List<StreamSubscription<Object?>> _subs = [];
  int? _shownSeconds;

  void _sync() {
    final left = recorder.isActive ? recorder.autoEndRemaining : null;
    if (left == null) {
      if (_shownSeconds != null) {
        _shownSeconds = null;
        unawaited(platform.hideEndReminder());
      }
      return;
    }
    final seconds = (left.inMilliseconds / 1000).ceil();
    if (seconds == _shownSeconds) return;
    _shownSeconds = seconds;
    unawaited(platform.showEndReminder(texts: texts(), seconds: seconds));
  }

  void _onChoice(MeetingEndChoice c) {
    // The card is shared with Live Translation: only answer our own.
    if (_shownSeconds == null) return;
    switch (c) {
      case EndStopNow():
        unawaited(platform.showMainWindow());
        unawaited(recorder.stop());
      case EndKeepRecording():
        recorder.keepRecording();
      case EndSnooze(:final minutes):
        recorder.snoozeEndReminders(minutes);
      case EndHover(:final hovered):
        recorder.endReminderHovered(hovered);
    }
  }

  void dispose() {
    recorder.removeListener(_sync);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}
