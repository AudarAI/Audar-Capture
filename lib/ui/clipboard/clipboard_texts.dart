import '../../core/clipboard/clip_list.dart';
import '../../core/clipboard/monitor_logic.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/clipboard_native.dart';
import '../../platform/screen_capture_native.dart';
import '../../services/clipboard/clipboard_manager.dart';

String clipTypeLabel(AppLocalizations l, ClipMeta c) => switch (c.contentType) {
      ClipContentType.text => isJsonText(c.textContent) ? 'JSON' : l.cbFilterText,
      ClipContentType.html => l.cbFilterRich,
      ClipContentType.image => l.cbFilterImage,
      ClipContentType.filePath => l.cbFilterFile,
    };

String clipAgeLabel(AppLocalizations l, DateTime then, DateTime now) => switch (relativeAge(then, now)) {
      (AgeUnit.justNow, _) => l.cbJustNow,
      (AgeUnit.minutes, final n) => l.cbMinutesAgo(n),
      (AgeUnit.hours, final n) => l.cbHoursAgo(n),
      (AgeUnit.days, final n) => l.cbDaysAgo(n),
      (AgeUnit.months, final n) => l.cbMonthsAgo(n),
    };

String clipFilterLabel(AppLocalizations l, ClipFilter? f) => switch (f) {
      null => l.cbFilterAll,
      ClipFilter.text => l.cbFilterText,
      ClipFilter.html => l.cbFilterRich,
      ClipFilter.image => l.cbFilterImage,
      ClipFilter.file => l.cbFilterFile,
      ClipFilter.pinned => l.cbFilterPinned,
    };

/// [ClipboardTexts] in the current UI language.
class L10nClipboardTexts implements ClipboardTexts {
  L10nClipboardTexts(this.l10n);
  final AppLocalizations Function() l10n;

  @override
  PanelTexts panel(String hotkey) {
    final l = l10n();
    return {
      'search': l.cbSearchPlaceholder,
      'filter.text': l.cbFilterText,
      'filter.html': l.cbFilterRich,
      'filter.image': l.cbFilterImage,
      'filter.file': l.cbFilterFile,
      'filter.pinned': l.cbFilterPinned,
      'noClips': l.cbNoClips,
      'noMatch': l.cbEmptySearch,
      'openHint': hotkey.isEmpty ? '' : l.cbOpenHint(hotkey),
      'clearAll': l.cbClearAll,
      'confirmClear': l.cbConfirmClear,
      'openApp': l.cbOpenApp,
      'paste': l.cbPaste,
      'pastePlain': l.cbPastePlain,
      'copy': l.cbCopy,
      'pin': l.cbPin,
      'unpin': l.cbUnpin,
      'delete': l.cbDelete,
      'open': l.cbOpenFile,
      'reveal': l.cbRevealFile,
    };
  }

  @override
  String footer(int count, int pinned, {required bool pinnedFilter}) {
    final l = l10n();
    return [l.cbClipCount(count), if (pinned > 0 && !pinnedFilter) l.cbPinnedCount(pinned)].join(' ');
  }

  @override
  String typeLabel(ClipMeta clip) => clipTypeLabel(l10n(), clip);

  @override
  String metaLine(ClipMeta clip, DateTime now) {
    final l = l10n();
    return [
      if (clip.sourceApp?.trim().isNotEmpty ?? false) clip.sourceApp!.trim(),
      clipAgeLabel(l, clip.createdAt, now),
      if (clip.useCount > 1) '${clip.useCount}x',
    ].join(' · ');
  }

  @override
  String get pasteFailed => l10n().cbPasteFailed;
  @override
  String get copied => l10n().cbCopied;
  @override
  String get copyFailed => l10n().cbCopyFailed;
  @override
  String get pinFailed => l10n().cbPinFailed;
  @override
  String get openFailed => l10n().cbOpenFailed;

  @override
  CaptureTexts get scrollCapture {
    final l = l10n();
    return {
      'selectHint': l.cbCaptureSelectScroll,
      'hint': l.cbCaptureScrollHint,
      'done': l.cbCaptureDone,
      'cancel': l.cbCaptureCancel,
    };
  }

  @override
  CaptureTexts get recording {
    final l = l10n();
    return {'selectHint': l.cbCaptureSelectRecording, 'stop': l.cbCaptureStop};
  }
}
