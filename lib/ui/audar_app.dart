import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../app/app_services.dart';
import '../l10n/app_localizations.dart';
import '../platform/app_tray.dart' show NoAppTray;
import '../services/auth/audar_auth.dart';
import '../services/meetings/meeting_recorder.dart';
import 'meetings/meeting_format.dart';
import '../services/live_translate/live_translate_session.dart';
import 'pages/clipboard_page.dart';
import 'pages/home_page.dart';
import 'pages/live_translation_page.dart';
import 'pages/login_page.dart';
import 'pages/logs_page.dart';
import 'pages/meeting_notes_page.dart';
import 'pages/settings_page.dart';
import 'pages/shortcuts_page.dart';
import 'permissions_ui.dart';
import 'theme/audar_theme.dart';
import 'theme/tokens.dart';

class AudarApp extends StatelessWidget {
  const AudarApp({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: services.settings,
    builder: (context, _) => MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: services.appLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: switch (services.settings.theme) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      },
      theme: audarTheme(Brightness.light),
      darkTheme: audarTheme(Brightness.dark),
      // Nothing is usable signed out: the login page replaces the whole app
      // (global hotkeys are gated too, see AppServices).
      home: ListenableBuilder(
        listenable: services.audarAuth,
        builder: (context, _) => services.audarAuth.status == AudarAuthStatus.signedIn
            ? HomeShell(services: services)
            : LoginPage(auth: services.audarAuth, settings: services.settings),
      ),
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.services});
  final AppServices services;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _meetingsIndex = 1;
  static const _liveTranslationIndex = 2;
  static const _clipboardIndex = 3;
  static const _settingsIndex = 5;
  static const _logsIndex = 6;
  int _index = 0;
  StreamSubscription<void>? _traySettings;
  StreamSubscription<Object?>? _meetingStart;
  StreamSubscription<void>? _subtitleFocus;
  StreamSubscription<void>? _clipboardOpen;

  @override
  void initState() {
    super.initState();
    widget.services.dictation.askGenspark.listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).askGensparkOpened)));
    });
    _traySettings = widget.services.tray.settingsRequests.listen((_) {
      if (mounted) setState(() => _index = _settingsIndex);
    });
    // "Start Recording" on the meeting-detected popup.
    _meetingStart = widget.services.meetingDetector.startRequests.listen((_) {
      if (mounted) setState(() => _index = _meetingsIndex);
    });
    // The floating subtitles handed back to the window.
    _subtitleFocus = widget.services.subtitlePresenter.focusRequests.listen((_) {
      if (mounted) setState(() => _index = _liveTranslationIndex);
    });
    // "Open app" on the clipboard panel.
    _clipboardOpen = widget.services.clipboard.openRequests.listen((_) {
      if (mounted) setState(() => _index = _clipboardIndex);
    });
  }

  void _openMeeting(String id) {
    widget.services.meetingToOpen.value = id;
    setState(() => _index = _meetingsIndex);
  }

  @override
  void dispose() {
    unawaited(_traySettings?.cancel());
    unawaited(_meetingStart?.cancel());
    unawaited(_subtitleFocus?.cancel());
    unawaited(_clipboardOpen?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final l = AppLocalizations.of(context);
    final pages = [
      HomePage(services: s),
      MeetingNotesPage(services: s),
      LiveTranslationPage(services: s, onOpenMeeting: _openMeeting),
      ClipboardPage(manager: s.clipboard, settings: s.settings, hotkeys: s.hotkeys),
      ShortcutsPage(hotkeys: s.hotkeys),
      SettingsPage(
        settings: s.settings,
        audarAuth: s.audarAuth,
        permissions: s.permissions,
        dragHelper: s.dragHelper,
        launchDiagnostics: s.launchDiagnostics,
        hasTray: s.tray is! NoAppTray,
      ),
      const LogsPage(),
    ];
    final nav = [
      (Icons.home_outlined, Icons.home_rounded, l.navHome),
      (Icons.sticky_note_2_outlined, Icons.sticky_note_2_rounded, l.navMeetingNotes),
      (Icons.g_translate_outlined, Icons.g_translate_rounded, l.navLiveTranslation),
      (Icons.content_paste_outlined, Icons.content_paste_rounded, l.navClipboard),
      (Icons.keyboard_outlined, Icons.keyboard_rounded, l.navShortcuts),
      (Icons.settings_outlined, Icons.settings_rounded, l.navSettings),
      (Icons.receipt_long_outlined, Icons.receipt_long_rounded, l.navLogs),
    ];
    final c = AudarColors.of(context);
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: AudarTokens.sidebarWidth,
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(right: BorderSide(color: c.hairline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 16, 18),
                  child: Row(
                    children: [
                      // The icon file has a transparent margin, so it is drawn
                      // larger than the 26 px mark it shows.
                      Image.asset('assets/app_icon.png', width: 32, height: 32, filterQuality: FilterQuality.medium),
                      const SizedBox(width: 7),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            l.appTitle,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: AudarTokens.fsLg,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                              color: c.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final (i, (icon, selectedIcon, label)) in nav.indexed) ...[
                  if (i == _logsIndex)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Divider(height: 1, color: c.hairline),
                    ),
                  _NavItem(
                    icon: icon,
                    selectedIcon: selectedIcon,
                    label: label,
                    selected: _index == i,
                    onTap: () => setState(() => _index = i),
                    trailing: switch (i) {
                      _meetingsIndex => _RecordingBadge(recorder: s.meetingRecorder),
                      _liveTranslationIndex => _LiveTranslateBadge(session: s.liveTranslate),
                      _ => null,
                    },
                  ),
                ],
                const Spacer(),
                _SidebarAccount(auth: s.audarAuth, onTap: () => setState(() => _index = _settingsIndex)),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: c.bg,
              child: Column(
                children: [
                  Expanded(child: pages[_index]),
                  PermissionBanner(permissions: s.permissions),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sidebar entry (34 px, chip radius, `--panel-2` when selected).
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
      child: Material(
        color: selected ? c.panel2 : Colors.transparent,
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
        child: InkWell(
          onTap: onTap,
          hoverColor: c.panelHover,
          borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(selected ? selectedIcon : icon, size: 19, color: selected ? c.ink : c.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AudarTokens.fsBase,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? c.ink : c.ink2,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Red dot and timer next to "Meeting Notes" while a meeting records.
class _RecordingBadge extends StatelessWidget {
  const _RecordingBadge({required this.recorder});
  final MeetingRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        if (!recorder.isActive) return const SizedBox.shrink();
        final paused = recorder.phase == MeetingRecPhase.paused;
        return Row(
          key: const Key('nav-recording'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: paused ? c.muted2 : c.rec, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              formatRecordingTime(recorder.elapsed),
              style: TextStyle(
                fontSize: AudarTokens.fsXs,
                color: c.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Green dot and timer next to "Live Translation" while a session runs.
class _LiveTranslateBadge extends StatelessWidget {
  const _LiveTranslateBadge({required this.session});
  final LiveTranslateSession session;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.isActive) return const SizedBox.shrink();
        return Row(
          key: const Key('nav-live-translate'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: session.isPaused ? c.muted2 : c.ok, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              formatRecordingTime(session.elapsed),
              style: TextStyle(
                fontSize: AudarTokens.fsXs,
                color: c.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Account button at the foot of the sidebar (`.sb-user`): opens Settings.
class _SidebarAccount extends StatelessWidget {
  const _SidebarAccount({required this.auth, required this.onTap});
  final AudarAuth auth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final a = auth.account;
        final signedIn = auth.status == AudarAuthStatus.signedIn;
        final name = signedIn
            ? [a?.displayName, a?.email].whereType<String>().firstWhere((s) => s.isNotEmpty, orElse: () => 'Audar')
            : l.audarSignIn;
        final balance = a?.balance;
        final plan = signedIn && balance != null ? '${balance.toStringAsFixed(2)} ${a!.currency}'.trim() : 'Audar';
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.hairline)),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: const Key('sidebar-account'),
              onTap: onTap,
              hoverColor: c.panel2,
              borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: signedIn ? c.ink : c.panel2,
                        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
                      ),
                      child: signedIn
                          ? Text(
                              name.characters.first.toUpperCase(),
                              style: TextStyle(color: c.bg, fontWeight: FontWeight.w600, fontSize: AudarTokens.fsMd),
                            )
                          : Icon(Icons.person_outline_rounded, size: 17, color: c.muted),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: AudarTokens.fsBase, fontWeight: FontWeight.w600, color: c.ink),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            plan,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AudarTokens.fsXs,
                              fontWeight: FontWeight.w500,
                              color: c.muted2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 16, color: c.muted2),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
