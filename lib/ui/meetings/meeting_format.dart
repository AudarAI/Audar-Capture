import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../l10n/app_localizations.dart';
import '../../services/meetings/meeting_models.dart';
import '../../services/meetings/meeting_recorder.dart';

/// intl locale name for the UI locale (`zh_Hant` → `zh_TW`).
String intlLocaleOf(BuildContext context) {
  final l = Localizations.localeOf(context);
  final name = l.scriptCode == 'Hant' ? 'zh_TW' : l.languageCode;
  return DateFormat.localeExists(name) ? name : 'en';
}

/// Recording timer: `mm:ss`, or `h:mm:ss` from one hour on.
String formatRecordingTime(Duration d) {
  final s = d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600, m = s % 3600 ~/ 60, sec = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// List row time: "Today 3:05 PM", "Yesterday 3:05 PM", else "Jun 26 3:05 PM".
String formatListTime(BuildContext context, DateTime at, {DateTime? now}) {
  final l = AppLocalizations.of(context);
  final loc = intlLocaleOf(context);
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(at.year, at.month, at.day);
  final time = DateFormat.jm(loc).format(at);
  if (day == today) return l.mnToday(time);
  if (day == today.subtract(const Duration(days: 1))) {
    return l.mnYesterday(time);
  }
  return '${DateFormat.MMMd(loc).format(at)} $time';
}

/// Detail meta line: "June 26 Fri 14:05".
String formatNoteDate(BuildContext context, DateTime at) {
  final loc = intlLocaleOf(context);
  return DateFormat.MMMMd(loc).add_E().add_Hm().format(at);
}

/// Direction of a transcript line from its first strong letter: Arabic (and
/// other right-to-left scripts) read right to left whatever the UI language.
TextDirection? transcriptDirection(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) || (r >= 0xFB1D && r <= 0xFEFC)) {
      return TextDirection.rtl;
    }
    if ((r >= 0x41 && r <= 0x5A) ||
        (r >= 0x61 && r <= 0x7A) ||
        (r >= 0xC0 && r < 0x0590)) {
      return TextDirection.ltr;
    }
  }
  return null;
}

/// What a transcript line's speaker is called: the name the user gave it,
/// else its default ([defaultSpeakerNames], on-device meetings), else
/// "Speaker n" from the label's number.
String speakerName(
  AppLocalizations l,
  String label,
  Map<String, String> names, [
  Map<String, DefaultSpeakerName> defaults = const {},
]) {
  final named = names[label]?.trim();
  if (named != null && named.isNotEmpty) return named;
  return switch (defaults[label]) {
    (kind: SpeakerNameKind.you, n: _) => l.mnSpeakerYou,
    (kind: SpeakerNameKind.others, n: _) => l.mnSpeakerOthers,
    (kind: SpeakerNameKind.numbered, :final n) => l.mnSpeaker(n),
    null => speakerDisplayName(label, names, (n) => l.mnSpeaker(n)),
  };
}

String meetingFailureText(AppLocalizations l, MeetingFailure? f) => switch (f) {
  MeetingFailure.microphone => l.mnFailMicrophone,
  MeetingFailure.noAudio => l.mnFailNoAudio,
  MeetingFailure.tooLarge => l.mnFailTooLarge,
  MeetingFailure.network => l.mnFailNetwork,
  MeetingFailure.auth => l.mnFailAuth,
  MeetingFailure.quota => l.mnFailQuota,
  MeetingFailure.upload || null => l.mnFailUpload,
};

/// Notes language choices: `auto`, then languages named in their own script.
const notesLanguages = [
  ('auto', ''),
  ('en', 'English'),
  ('zh', '中文'),
  ('ja', '日本語'),
  ('ko', '한국어'),
  ('es', 'Español'),
  ('fr', 'Français'),
  ('de', 'Deutsch'),
  ('pt', 'Português'),
  ('ru', 'Русский'),
  ('ar', 'العربية'),
];

String notesLanguageLabel(AppLocalizations l, String code) {
  if (code == 'auto') return l.mnNotesLanguageAuto;
  return notesLanguages.where((e) => e.$1 == code).firstOrNull?.$2 ?? code;
}
