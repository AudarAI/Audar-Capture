/// Why the end reminder is showing.
enum MeetingEndReason {
  /// No live transcript for [MeetingEndWatcher.noContentIdle].
  noContent,

  /// The meeting app let go of the microphone for [MeetingEndWatcher.appReleaseSustain].
  appRelease,
}

enum MeetingEndAction { none, remind, stop }

/// When to offer to end a meeting recording (original `MeetingEndDetector`,
/// the no-content detector and `MainApp`'s v3 end countdown):
///
/// - **no content**: nothing transcribed for 60 s;
/// - **app release**: a meeting app was seen on the microphone during this
///   recording, and none has held it for 5 s (fires once per release);
/// - the reminder counts down 60 s (frozen while hovered); at zero the
///   recording stops;
/// - "Keep recording" hides it; the no-content clock restarts (so it asks
///   again after another idle minute) and, if it came from app release,
///   that stays quiet until a meeting app takes the microphone again;
/// - speech while it shows dismisses it the same way; a meeting app taking
///   the microphone again dismisses an app-release reminder;
/// - while snoozed (`preferences.meetingAutoEndSnoozeUntilSec`) reminders are
///   settled as "keep recording" without showing.
///
/// Pure state: the recorder feeds it the time and events.
class MeetingEndWatcher {
  MeetingEndWatcher({
    this.noContentIdle = const Duration(seconds: 60),
    this.appReleaseSustain = const Duration(seconds: 5),
    this.countdown = const Duration(seconds: 60),
  });

  final Duration noContentIdle;
  final Duration appReleaseSustain;
  final Duration countdown;

  bool _enabled = false;
  DateTime? _lastActivity;
  DateTime? _deadline;
  Duration? _frozen;
  MeetingEndReason? _reason;
  bool _everSawApp = false;
  bool _suppressRelease = false;
  bool _releaseFired = false;
  DateTime? _releaseSince;
  bool _hasApp = false;

  bool get showing => _reason != null;
  MeetingEndReason? get reason => _reason;

  Duration? remaining(DateTime now) {
    if (_reason == null) return null;
    if (_frozen case final f?) return f;
    final left = _deadline!.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// A new recording; [enabled] is `preferences.meetingAutoEndEnabled` (read
  /// once, like the original), [hasMeetingApp] the current detector state.
  void start(DateTime now, {required bool enabled, required bool hasMeetingApp}) {
    _enabled = enabled;
    _lastActivity = now;
    _deadline = null;
    _frozen = null;
    _reason = null;
    _everSawApp = false;
    _suppressRelease = false;
    _releaseFired = false;
    _releaseSince = null;
    _hasApp = false;
    meetingApps(now, hasMeetingApp);
  }

  void stop() {
    _enabled = false;
    _hide();
  }

  void _hide() {
    _reason = null;
    _deadline = null;
    _frozen = null;
  }

  /// Settles a reminder from [reason] as "keep recording" (also what snooze
  /// and speech do): an app-release one stays quiet until reacquired.
  void _settle(DateTime now, MeetingEndReason? reason) {
    _lastActivity = now;
    if (reason == MeetingEndReason.appRelease) {
      _suppressRelease = true;
      _releaseSince = null;
    }
    _hide();
  }

  /// Something was transcribed.
  void activity(DateTime now) {
    _lastActivity = now;
    if (showing) _settle(now, _reason);
  }

  /// Whether any (sustained) meeting app currently holds the microphone.
  void meetingApps(DateTime now, bool present) {
    _hasApp = present;
    if (present) {
      _everSawApp = true;
      _suppressRelease = false;
      _releaseFired = false;
      _releaseSince = null;
      if (_reason == MeetingEndReason.appRelease) _hide();
      return;
    }
    if (!_everSawApp || _suppressRelease || _releaseFired || _releaseSince != null || showing) return;
    _releaseSince = now;
  }

  /// Recording paused: the no-content clock stops and a reminder goes away.
  void paused(DateTime now) => _hide();

  void resumed(DateTime now) => _lastActivity = now;

  void keepRecording(DateTime now) => _settle(now, _reason);

  /// The pointer is over the reminder: the countdown waits.
  void hovered(DateTime now, bool on) {
    if (!showing) return;
    if (on && _frozen == null) {
      _frozen = remaining(now);
    } else if (!on && _frozen != null) {
      _deadline = now.add(_frozen!);
      _frozen = null;
    }
  }

  /// Called every tick while recording ([listening]: the live transcript is
  /// connected, so silence means silence; [snoozed]: reminders are muted).
  MeetingEndAction tick(DateTime now, {required bool recording, required bool listening, required bool snoozed}) {
    if (!_enabled) return MeetingEndAction.none;
    if (showing) {
      if (_frozen == null && !now.isBefore(_deadline!)) {
        _hide();
        return MeetingEndAction.stop;
      }
      return MeetingEndAction.none;
    }
    MeetingEndReason? fire;
    if (_releaseSince case final since? when !_hasApp && now.difference(since) >= appReleaseSustain) {
      _releaseSince = null;
      _releaseFired = true;
      fire = MeetingEndReason.appRelease;
    } else if (recording && listening && now.difference(_lastActivity ?? now) >= noContentIdle) {
      fire = MeetingEndReason.noContent;
    }
    if (fire == null) return MeetingEndAction.none;
    if (snoozed) {
      _settle(now, fire);
      return MeetingEndAction.none;
    }
    _reason = fire;
    _deadline = now.add(countdown);
    _frozen = null;
    return MeetingEndAction.remind;
  }
}
