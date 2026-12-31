import 'dart:async';

import '../../core/log/logger.dart';
import '../../platform/meeting_detect_native.dart';

const _log = Logger('meeting-detect');

/// Meeting clients on the allow-list.
const meetingAppBundleIds = {
  'us.zoom.xos',
  'com.microsoft.teams',
  'com.microsoft.teams2',
  'com.cisco.webexmeetingsapp',
  'com.webex.meetingmanager',
  'com.apple.facetime',
  'com.loom.desktop',
  'com.larksuite.larkapp',
  'com.electron.lark',
  'com.bytedance.macos.feishu',
  'com.tencent.meeting',
  'com.tencent.tencentmeeting',
  'com.tencent.xinwechat',
  'com.tinyspeck.slackmacgap',
  'com.hnc.discord',
  'ru.keepcoder.telegram',
  'net.whatsapp.whatsapp',
};

/// Browsers: a web meeting (Meet, Teams web…) shows up as the browser.
const browserBundleIds = {
  'com.apple.safari',
  'com.google.chrome',
  'com.google.chrome.beta',
  'com.google.chrome.canary',
  'org.chromium.chromium',
  'com.microsoft.edgemac',
  'com.brave.browser',
  'org.mozilla.firefox',
  'com.operasoftware.opera',
  'com.vivaldi.vivaldi',
  'company.thebrowser.browser',
  'company.thebrowser.dia',
  'app.zen-browser.zen',
  'ai.perplexity.comet',
};

/// Whether an app holding the microphone looks like a meeting.
bool isMeetingAppBundleId(String bundleId) {
  final id = bundleId.toLowerCase();
  return id.startsWith('us.zoom.') ||
      meetingAppBundleIds.contains(id) ||
      browserBundleIds.contains(id);
}

class _Session {
  _Session(this.id, this.app, this.timer);
  final String id;
  final MicApp app;
  Timer? timer;
  bool sustained = false;
}

/// Offers to record when a meeting app starts using the microphone:
///
/// - each app holding the mic is a session (`bundleId@startMs`); a new pid
///   or a release followed by a new grab starts a new session;
/// - a session counts only after holding the mic for [sustain] (filters
///   device tests and teardown blips);
/// - each session pops up at most once, never while Audar itself records
///   ([micBusy]) and only while [enabled] (signed in to Audar, which
///   recording needs).
class MeetingDetector {
  MeetingDetector({
    required this.platform,
    required this.enabled,
    required this.micBusy,
    required this.texts,
    this.sustain = const Duration(seconds: 5),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final MeetingDetectPlatform platform;
  final bool Function() enabled;
  final bool Function() micBusy;
  final MeetingDetectTexts Function() texts;
  final Duration sustain;
  final DateTime Function() _clock;

  final Map<String, _Session> _sessions = {};
  final Set<String> _notified = {};
  final _startRequests = StreamController<MicApp>.broadcast();
  final List<StreamSubscription<Object?>> _subs = [];
  final _presence = StreamController<bool>.broadcast();
  bool _present = false;
  MicApp? _shown;
  bool _running = false;
  bool _supported = false;

  /// "Start Recording" on the popup, with the app it was shown for.
  Stream<MicApp> get startRequests => _startRequests.stream;

  /// Whether the OS can report microphone use (macOS 14.2+).
  bool get supported => _supported;

  /// Whether a meeting app has held the microphone for [sustain] and still
  /// does — the end-of-meeting signal.
  bool get meetingAppPresent => _present;
  Stream<bool> get meetingAppPresence => _presence.stream;

  void _updatePresence() {
    final now = _sessions.values.any((s) => s.sustained);
    if (now == _present) return;
    _present = now;
    _presence.add(now);
  }

  /// Starts or stops monitoring to match [enabled]. Safe to call repeatedly.
  Future<void> sync() async {
    if (enabled() && !_running) {
      _running = true;
      if (_subs.isEmpty) {
        _subs
          ..add(platform.micApps.listen(_onApps))
          ..add(
            platform.popupStart.listen((_) {
              final app = _shown;
              _shown = null;
              if (app != null) _startRequests.add(app);
            }),
          )
          ..add(platform.popupDismissed.listen((_) => _shown = null));
      }
      _supported = await platform.start();
      _log.info(
        _supported
            ? 'monitoring microphone use'
            : 'microphone use cannot be monitored on this system',
      );
    } else if (!enabled() && _running) {
      _running = false;
      await platform.stop();
      _onApps(const []);
      await hidePopup();
    }
  }

  void _onApps(List<MicApp> apps) {
    final meeting = {
      for (final a in apps.where((a) => isMeetingAppBundleId(a.bundleId)))
        a.bundleId: a,
    };
    for (final key in _sessions.keys.toList()) {
      final s = _sessions[key]!;
      final now = meeting[key];
      if (now == null || now.pid != s.app.pid) {
        s.timer?.cancel();
        _sessions.remove(key);
        _log.info('session ended ${s.id}');
      }
    }
    for (final a in meeting.values) {
      if (_sessions.containsKey(a.bundleId)) continue;
      final id = '${a.bundleId}@${_clock().millisecondsSinceEpoch}';
      final s = _Session(id, a, null);
      s.timer = Timer(sustain, () {
        s.sustained = true;
        s.timer = null;
        _log.info('session sustained $id (${a.name})');
        _updatePresence();
        _maybeShow();
      });
      _sessions[a.bundleId] = s;
      _log.info('session started $id (${a.name})');
    }
    _updatePresence();
    _maybeShow();
  }

  void _maybeShow() {
    if (!_running || !enabled()) return;
    final candidates =
        _sessions.values
            .where((s) => s.sustained && !_notified.contains(s.id))
            .toList()
          ..sort(
            (a, b) => a.app.bundleId.toLowerCase().compareTo(
              b.app.bundleId.toLowerCase(),
            ),
          );
    if (candidates.isEmpty) return;
    if (micBusy()) {
      _log.info('skip popup, microphone busy');
      return;
    }
    final s = candidates.first;
    _notified.add(s.id);
    _shown = s.app;
    _log.info('showing popup for ${s.app.name} (${s.app.bundleId})');
    unawaited(
      platform.showPopup(
        appName: s.app.name,
        bundleId: s.app.bundleId,
        texts: texts(),
      ),
    );
  }

  Future<void> hidePopup() async {
    if (_shown == null) return;
    _shown = null;
    await platform.hidePopup();
  }

  Future<void> dispose() async {
    for (final s in _sessions.values) {
      s.timer?.cancel();
    }
    _sessions.clear();
    for (final sub in _subs) {
      await sub.cancel();
    }
    if (_running) await platform.stop();
    await _startRequests.close();
    await _presence.close();
  }
}
