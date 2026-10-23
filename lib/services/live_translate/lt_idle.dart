enum LtIdleAction { none, remind, stop }

/// When to offer to end a Live Translation session (original
/// `LiveTranslateIdleDetector` + `MainApp`'s v3 end countdown):
///
/// - armed by the first transcript activity — opening silence never reminds;
/// - no activity for [idle] (30 s) shows the countdown card ([countdown],
///   60 s, frozen while hovered); at zero the session ends and is saved;
/// - activity while it shows dismisses it; "Keep translating" hides it and
///   asks again after [reRemind] (60 s) if the session stays idle;
/// - pausing hides it and stops the clock; resuming counts as activity;
/// - a broken connection is not idleness (the caller passes `listening`);
/// - while reminders are snoozed they are settled as "keep translating".
///
/// Pure state: the session feeds it the time and events.
class LtIdleWatcher {
  LtIdleWatcher({
    this.idle = const Duration(seconds: 30),
    this.countdown = const Duration(seconds: 60),
    this.reRemind = const Duration(seconds: 60),
  });

  final Duration idle;
  final Duration countdown;
  final Duration reRemind;

  bool _armed = false;
  bool _paused = false;
  DateTime? _lastActivity;
  DateTime? _quietUntil;
  DateTime? _deadline;
  Duration? _frozen;

  bool get showing => _deadline != null || _frozen != null;

  Duration? remaining(DateTime now) {
    if (!showing) return null;
    if (_frozen case final f?) return f;
    final left = _deadline!.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  void start() {
    _armed = false;
    _paused = false;
    _lastActivity = null;
    _quietUntil = null;
    _hide();
  }

  void stop() {
    _armed = false;
    _hide();
  }

  void _hide() {
    _deadline = null;
    _frozen = null;
  }

  void activity(DateTime now) {
    _armed = true;
    _lastActivity = now;
    _quietUntil = null;
    _hide();
  }

  void paused(DateTime now) {
    _paused = true;
    _hide();
  }

  void resumed(DateTime now) {
    _paused = false;
    if (_armed) activity(now);
  }

  void keepTranslating(DateTime now) {
    _hide();
    _quietUntil = now.add(reRemind);
  }

  void hovered(DateTime now, bool on) {
    if (!showing) return;
    if (on && _frozen == null) {
      _frozen = remaining(now);
      _deadline = null;
    } else if (!on && _frozen != null) {
      _deadline = now.add(_frozen!);
      _frozen = null;
    }
  }

  LtIdleAction tick(DateTime now, {required bool listening, required bool snoozed}) {
    if (showing) {
      if (_deadline case final d? when !now.isBefore(d)) {
        _hide();
        return LtIdleAction.stop;
      }
      return LtIdleAction.none;
    }
    if (!_armed || _paused || !listening) {
      // A dead connection is not silence: restart the clock once it is back.
      if (!listening && _armed) _lastActivity = now;
      return LtIdleAction.none;
    }
    if (now.difference(_lastActivity!) < idle) return LtIdleAction.none;
    if (_quietUntil case final q? when now.isBefore(q)) return LtIdleAction.none;
    if (snoozed) {
      keepTranslating(now);
      return LtIdleAction.none;
    }
    _deadline = now.add(countdown);
    return LtIdleAction.remind;
  }
}
