import 'dart:async';

import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../platform/app_tray.dart';
import '../platform/float_bar_panel.dart';
import '../services/dictation/dictation_controller.dart';
import '../services/stats/record_stats.dart';
import '../ui/float_bar.dart';
import 'settings_repository.dart';

/// Keeps the menu bar item in step with the app (SPEC GH-3..GH-5): menu texts
/// in the UI language, stats, the chosen microphone, the Dock option and the
/// recording icon; stores tray microphone picks and shows the tray hint the
/// first time the window goes to the tray.
class TrayPresenter {
  TrayPresenter({
    required this.tray,
    required this.settings,
    required this.stats,
    required this.dictation,
    required this.l10n,
    required this.version,
  }) {
    settings.addListener(_sync);
    stats.addListener(_sync);
    dictation.addListener(_syncRecording);
    _subs = [
      tray.microphoneSelections.listen(
        (m) => settings.selectMicrophone(m.id, m.label),
      ),
      tray.hiddenToTray.listen((_) => _maybeShowHint()),
    ];
    _sync();
  }

  final AppTray tray;
  final SettingsRepository settings;
  final RecordStats stats;
  final DictationController dictation;

  /// Strings in the currently selected UI language.
  final AppLocalizations Function() l10n;
  final String version;

  late final List<StreamSubscription<void>> _subs;
  TrayMenu? _menu;
  bool? _autoHideDock;
  bool _recording = false;

  TrayMenu menu() {
    final l = l10n();
    return TrayMenu(
      show: l.trayShowWindow,
      hide: l.trayHideWindow,
      openSettings: l.trayOpenSettings,
      quit: l.trayQuit,
      tooltip: l.trayTooltip,
      microphone: l.trayMicrophone,
      micAutoDetect: l.trayMicAutoDetect,
      micDefault: l.trayMicDefault,
      noMicDevices: l.trayNoMicDevices,
      timeSaved: l.trayTimeSaved('${stats.timeSaved}'),
      wordCount: l.trayWordCount(
        NumberFormat.decimalPattern(l.localeName).format(stats.totalWords),
      ),
      version: l.trayVersion(version),
      selectedMicrophone: settings.selectedMicrophone,
    );
  }

  void _sync() {
    final next = menu();
    if (next != _menu) {
      _menu = next;
      unawaited(tray.setMenu(next));
    }
    final hide = settings.autoHideDockIcon;
    if (hide != _autoHideDock) {
      _autoHideDock = hide;
      unawaited(tray.setAutoHideDockIcon(hide));
    }
  }

  void _syncRecording() {
    final busy = dictation.isRecording || dictation.isProcessing;
    if (busy == _recording) return;
    _recording = busy;
    unawaited(tray.setRecording(busy));
  }

  /// Shown once ever.
  void _maybeShowHint() {
    if (settings.hasSeenTrayHint) return;
    settings.hasSeenTrayHint = true;
    final l = l10n();
    unawaited(
      tray.showHint(
        TrayHint(
          title: l.trayHintTitle,
          description: l.trayHintDescription,
          settingsHint: l.trayHintSettingsHint,
          openSettings: l.trayOpenSettings,
          dismiss: l.trayHintDismiss,
        ),
      ),
    );
  }

  void dispose() {
    settings.removeListener(_sync);
    stats.removeListener(_sync);
    dictation.removeListener(_syncRecording);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}

/// Mirrors the dictation state onto the native capsule shown over other apps
/// (SPEC GH-6), including the live transcript while recording. Final states stay up for [linger], then it hides.
class FloatBarPresenter {
  FloatBarPresenter({
    required this.panel,
    required this.dictation,
    required this.l10n,
    this.linger = const Duration(milliseconds: 1500),
  }) {
    dictation.addListener(_onStatus);
  }

  final FloatBarPanel panel;
  final DictationController dictation;
  final AppLocalizations Function() l10n;
  final Duration linger;

  /// Level changes smaller than this are not sent (frames arrive ~12/s).
  static const levelStep = 0.04;

  Timer? _hideTimer;
  ({String phase, String label, String text, double level})? _last;

  void _onStatus() {
    final s = dictation.value;
    if (s.phase == DictationPhase.idle) {
      _hide();
      return;
    }
    final active = switch (s.phase) {
      DictationPhase.opening ||
      DictationPhase.recording ||
      DictationPhase.thinking => true,
      _ => false,
    };
    final next = (
      phase: s.phase.name,
      label: floatBarLabel(l10n(), s),
      text: s.phase == DictationPhase.recording ? s.partial : '',
      level: s.level,
    );
    final last = _last;
    final same =
        last != null &&
        last.phase == next.phase &&
        last.label == next.label &&
        last.text == next.text &&
        (next.level - last.level).abs() < levelStep;
    if (!same) {
      _last = next;
      unawaited(
        panel.update(
          phase: next.phase,
          label: next.label,
          text: next.text,
          level: next.level,
        ),
      );
    }
    _hideTimer?.cancel();
    _hideTimer = active ? null : Timer(linger, _hide);
  }

  void _hide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_last == null) return;
    _last = null;
    unawaited(panel.hide());
  }

  void dispose() {
    _hideTimer?.cancel();
    dictation.removeListener(_onStatus);
  }
}
