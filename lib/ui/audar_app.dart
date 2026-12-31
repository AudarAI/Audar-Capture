import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app/app_services.dart';
import '../core/permissions/permission_rules.dart' show PermissionKind;
import '../l10n/app_localizations.dart';
import '../platform/app_tray.dart' show NoAppTray;
import '../platform/window_chrome.dart';
import '../services/auth/audar_auth.dart';
import '../services/onboarding/first_run_controller.dart';
import '../services/meetings/meeting_recorder.dart';
import 'first_run/first_run_flow.dart';
import 'home/home_model.dart';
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
import 'widgets/components.dart';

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
      // Tint the native title bar like the sidebar, in the theme in use.
      builder: (context, child) {
        unawaited(
          WindowChrome.sync(
            mode: services.settings.theme,
            color: AudarColors.of(context).chrome,
          ),
        );
        return child!;
      },
      // Nothing is usable signed out: the login page replaces the whole app
      // (global hotkeys are gated too, see AppServices).
      home: ListenableBuilder(
        listenable: services.audarAuth,
        builder: (context, _) =>
            services.audarAuth.status == AudarAuthStatus.signedIn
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
  static const _shortcutsIndex = 4;
  static const _settingsIndex = 5;
  static const _logsIndex = 6;
  int _index = 0;
  bool _collapsed = false;
  StreamSubscription<void>? _traySettings;
  StreamSubscription<Object?>? _meetingStart;
  StreamSubscription<void>? _subtitleFocus;
  StreamSubscription<void>? _clipboardOpen;

  /// The first-run guide; it replaces the whole shell while open.
  late final FirstRunController _firstRun;
  bool _firstRunVisible = false;

  /// Home's view state, kept here so a failure seen on another page is still
  /// on Home when the user comes back.
  late final HomeModel _home = HomeModel(
    dictation: widget.services.dictation,
    hotkeys: widget.services.hotkeys,
    settings: widget.services.settings,
    shortcutActive: widget.services.globalHotkeys?.active,
    cloudFallback: widget.services.cloudFallback,
    engine: widget.services.edge,
  );

  /// Home's New meeting / Import file, taken by Meeting Notes when it opens.
  final _meetingActions = ValueNotifier<MeetingAction?>(null);

  @override
  void initState() {
    super.initState();
    final s = widget.services;
    _firstRun = FirstRunController(
      settings: s.settings,
      permissions: s.permissions,
      hotkeys: s.hotkeys,
      dictation: s.dictation,
      microphones: s.microphones,
      onDevice: s.dictationOnDevice,
      shortcutActive: s.globalHotkeys?.active,
    )..showIfFirstRun();
    _firstRunVisible = _firstRun.visible;
    _firstRun.addListener(_onFirstRunChanged);
    _home; // Start following dictation before Home is first shown.
    widget.services.dictation.askAudar.listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).askAudarOpened)),
      );
    });
    _traySettings = widget.services.tray.settingsRequests.listen((_) {
      if (mounted) setState(() => _index = _settingsIndex);
    });
    // "Start Recording" on the meeting-detected popup.
    _meetingStart = widget.services.meetingDetector.startRequests.listen((_) {
      if (mounted) setState(() => _index = _meetingsIndex);
    });
    // The floating subtitles handed back to the window.
    _subtitleFocus = widget.services.subtitlePresenter.focusRequests.listen((
      _,
    ) {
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

  void _go(int index) => setState(() => _index = index);

  void _onFirstRunChanged() {
    if (mounted && _firstRun.visible != _firstRunVisible) {
      setState(() => _firstRunVisible = _firstRun.visible);
    }
  }

  /// Help › Replay setup guide (account menu and Settings).
  void _replaySetup() => _firstRun.replay();

  /// Opens Meeting Notes and has it run [action] through its own flow.
  void _meetingAction(MeetingAction action) {
    _meetingActions.value = action;
    _go(_meetingsIndex);
  }

  /// The empty Home list's practice action. Until the first-run practice
  /// flow exists (#49) it starts a hands-free dictation right on Home, whose
  /// result lands in Recent dictations; point it at that flow once it does.
  void _practice() => _home.startCapture();

  @override
  void dispose() {
    _firstRun
      ..removeListener(_onFirstRunChanged)
      ..dispose();
    unawaited(_traySettings?.cancel());
    unawaited(_meetingStart?.cancel());
    unawaited(_subtitleFocus?.cancel());
    unawaited(_clipboardOpen?.cancel());
    _home.dispose();
    _meetingActions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    if (_firstRunVisible) {
      return FirstRunFlow(
        controller: _firstRun,
        onChangeShortcut: () {
          _firstRun.skip();
          _go(_shortcutsIndex);
        },
      );
    }
    final l = AppLocalizations.of(context);
    final pages = [
      HomePage(
        model: _home,
        onNewMeeting: () => _meetingAction(MeetingAction.newMeeting),
        onImportFile: () => _meetingAction(MeetingAction.importFile),
        onPractice: _practice,
        onOpenShortcuts: () => _go(_shortcutsIndex),
        onFixShortcut: () =>
            unawaited(s.permissions.openSettings(PermissionKind.accessibility)),
      ),
      MeetingNotesPage(services: s, actionRequests: _meetingActions),
      LiveTranslationPage(services: s, onOpenMeeting: _openMeeting),
      ClipboardPage(
        manager: s.clipboard,
        settings: s.settings,
        hotkeys: s.hotkeys,
      ),
      ShortcutsPage(hotkeys: s.hotkeys),
      SettingsPage(
        settings: s.settings,
        audarAuth: s.audarAuth,
        permissions: s.permissions,
        dragHelper: s.dragHelper,
        launchDiagnostics: s.launchDiagnostics,
        hasTray: s.tray is! NoAppTray,
        edge: s.edge,
        speakers: s.speakers,
        fileDialogs: s.fileDialogs,
        onReplaySetup: _replaySetup,
      ),
      const LogsPage(),
    ];
    // Workspaces up top; Settings sits with the setup card at the foot, and
    // Logs are reached from the account menu.
    final nav = [
      (LucideIcons.house, l.navHome),
      (LucideIcons.notebookPen, l.navMeetingNotes),
      (LucideIcons.languages, l.navLiveTranslation),
      (LucideIcons.clipboardList, l.navClipboard),
      (LucideIcons.keyboard, l.navShortcuts),
    ];
    final c = AudarColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final rail = _collapsed;
    final width = rail ? 68.0 : AudarTokens.sidebarWidth;
    Widget navItem(int i, IconData icon, String label) => _NavItem(
      icon: icon,
      label: label,
      rail: rail,
      selected: _index == i,
      onTap: () => _go(i),
      trailing: switch (i) {
        _meetingsIndex => _RecordingBadge(
          recorder: s.meetingRecorder,
          rail: rail,
        ),
        _liveTranslationIndex => _LiveTranslateBadge(
          session: s.liveTranslate,
          rail: rail,
        ),
        _ => null,
      },
    );
    return Scaffold(
      backgroundColor: c.chrome,
      body: Column(
        children: [
          _TopBar(
            services: s,
            collapsed: rail,
            onToggleSidebar: () => setState(() => _collapsed = !_collapsed),
            onSettings: () => _go(_settingsIndex),
            onLogs: () => _go(_logsIndex),
            onReplaySetup: _replaySetup,
          ),
          Expanded(
            child: Row(
              children: [
                AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : AudarTokens.slow,
                  curve: AudarTokens.ease,
                  width: width,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: width,
                      maxWidth: width,
                      // Scrolls only when the window is too short for it all;
                      // otherwise the setup card and Settings sit at the foot.
                      child: CustomScrollView(
                        slivers: [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _Brand(rail: rail),
                                for (final (i, (icon, label)) in nav.indexed)
                                  navItem(i, icon, label),
                                const Spacer(),
                                const SizedBox(height: AudarTokens.s4),
                                PermissionBanner(
                                  permissions: s.permissions,
                                  collapsed: rail,
                                  onExpand: () =>
                                      setState(() => _collapsed = false),
                                ),
                                const SizedBox(height: AudarTokens.s3),
                                navItem(
                                  _settingsIndex,
                                  LucideIcons.settings,
                                  l.navSettings,
                                ),
                                const SizedBox(height: AudarTokens.s3),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 0, 10, 10),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.bg,
                        borderRadius: BorderRadius.circular(
                          AudarTokens.radiusSheet,
                        ),
                        border: Border.all(color: c.hairline),
                        boxShadow: [
                          BoxShadow(
                            color: c.shadow.withValues(alpha: c.shadow.a * 0.5),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AudarTokens.radiusSheet,
                        ),
                        // Pages switch instantly, like native panes: a fade
                        // would leave the page invisible while macOS throttles
                        // frames for a window in the background.
                        child: Padding(
                          padding: const EdgeInsets.only(top: AudarTokens.s6),
                          child: pages[_index],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The app mark and name at the top of the sidebar; the mark alone on the rail.
class _Brand extends StatelessWidget {
  const _Brand({required this.rail});
  final bool rail;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    if (rail) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(0, 6, 0, 22),
        child: Center(child: AudarLogo(size: 26)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 6, 16, 22),
      child: Row(
        children: [
          const AudarLogo(size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l.appTitle,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: TextStyle(
                fontFamily: AudarTokens.display,
                fontSize: AudarTokens.fsLg + 2,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The bar across the top of the window, on the canvas: the sidebar toggle
/// on the left, appearance and the account on the right.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.services,
    required this.collapsed,
    required this.onToggleSidebar,
    required this.onSettings,
    required this.onLogs,
    required this.onReplaySetup,
  });
  final AppServices services;
  final bool collapsed;
  final VoidCallback onToggleSidebar;
  final VoidCallback onSettings;
  final VoidCallback onLogs;
  final VoidCallback onReplaySetup;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final settings = services.settings;
    final (themeIcon, themeLabel, nextTheme) = switch (settings.theme) {
      'light' => (LucideIcons.sun, l.themeLight, 'dark'),
      'dark' => (LucideIcons.moon, l.themeDark, 'system'),
      _ => (LucideIcons.sunMoon, l.themeSystem, 'light'),
    };
    Widget iconButton({
      required Key key,
      required String tooltip,
      required IconData icon,
      required VoidCallback onPressed,
    }) => IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 19,
      style: IconButton.styleFrom(
        foregroundColor: c.ink2,
        hoverColor: c.chromeHover,
        minimumSize: const Size(36, 36),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
        ),
      ),
      icon: AnimatedSwitcher(
        duration: AudarTokens.state,
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween(begin: 0.8, end: 1.0).animate(a),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Icon(icon, key: ValueKey(icon)),
      ),
    );
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            iconButton(
              key: const Key('sidebar-toggle'),
              tooltip: collapsed ? l.sidebarShow : l.sidebarHide,
              icon: LucideIcons.panelLeft,
              onPressed: onToggleSidebar,
            ),
            const Spacer(),
            iconButton(
              key: const Key('theme-toggle'),
              tooltip: l.appearanceTooltip(themeLabel),
              icon: themeIcon,
              onPressed: () => settings.theme = nextTheme,
            ),
            const SizedBox(width: 4),
            _AccountMenu(
              auth: services.audarAuth,
              onSettings: onSettings,
              onLogs: onLogs,
              onReplaySetup: onReplaySetup,
            ),
          ],
        ),
      ),
    );
  }
}

/// The account, top right: who is signed in, the balance, Settings, Logs,
/// Help (replay the setup guide) and sign out.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.auth,
    required this.onSettings,
    required this.onLogs,
    required this.onReplaySetup,
  });
  final AudarAuth auth;
  final VoidCallback onSettings;
  final VoidCallback onLogs;
  final VoidCallback onReplaySetup;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final a = auth.account;
        final email = a?.email ?? '';
        final name = [a?.displayName, a?.email].whereType<String>().firstWhere(
          (x) => x.isNotEmpty,
          orElse: () => 'Audar',
        );
        final balance = a?.balance;
        final initial = name.characters.first.toUpperCase();
        final seed = email.isNotEmpty ? email : name;
        Widget item(IconData icon, String label, VoidCallback onPressed) =>
            MenuItemButton(
              onPressed: onPressed,
              leadingIcon: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(icon, size: 17, color: c.muted),
              ),
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll(Size(296, 38)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 14),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AudarTokens.radiusButton - 2,
                    ),
                  ),
                ),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (s) =>
                      s.contains(WidgetState.hovered) ||
                          s.contains(WidgetState.focused)
                      ? c.panel2
                      : null,
                ),
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                foregroundColor: WidgetStatePropertyAll(c.ink),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(
                    fontSize: AudarTokens.fsBase,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              child: Text(label),
            );
        return MenuAnchor(
          alignmentOffset: const Offset(-268, 8),
          style: MenuStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
                side: BorderSide(color: c.hairlineStrong),
              ),
            ),
          ),
          menuChildren: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(
                children: [
                  _Avatar(initial: initial, seed: seed, size: 44),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AudarTokens.fsLg,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: c.ink,
                          ),
                        ),
                        if (email.isNotEmpty && email != name)
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AudarTokens.fsSm + 0.5,
                              color: c.muted,
                            ),
                          ),
                        if (balance != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              l.audarBalance(
                                '${balance.toStringAsFixed(2)} ${a!.currency}'
                                    .trim(),
                              ),
                              style: TextStyle(
                                fontSize: AudarTokens.fsSm + 0.5,
                                color: c.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 13, color: c.hairline),
            item(LucideIcons.settings, l.navSettings, onSettings),
            item(LucideIcons.scrollText, l.navLogs, onLogs),
            item(LucideIcons.circleHelp, l.frReplay, onReplaySetup),
            Divider(height: 13, color: c.hairline),
            item(LucideIcons.logOut, l.audarSignOut, auth.signOut),
          ],
          builder: (context, controller, _) => Tooltip(
            message: l.accountMenu,
            child: Hoverable(
              cursor: SystemMouseCursors.click,
              builder: (context, hovered) => GestureDetector(
                key: const Key('sidebar-account'),
                onTap: () =>
                    controller.isOpen ? controller.close() : controller.open(),
                child: AnimatedContainer(
                  duration: AudarTokens.fast,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: controller.isOpen || hovered
                        ? c.chromeHover
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      AudarTokens.radiusButton,
                    ),
                  ),
                  child: _Avatar(initial: initial, seed: seed, size: 28),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A round initial on a muted colour chosen from the account, so the same
/// person always gets the same colour.
class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.initial,
    required this.seed,
    required this.size,
  });
  final String initial;
  final String seed;
  final double size;

  static const _palette = [
    Color(0xFF6E56CF),
    Color(0xFF2F7D6D),
    Color(0xFFC2603D),
    Color(0xFF3B6FB6),
    Color(0xFF9A4F7C),
    Color(0xFF7A6A2E),
  ];

  @override
  Widget build(BuildContext context) {
    final colour =
        _palette[seed.codeUnits.fold<int>(
              0,
              (h, u) => (h * 31 + u) & 0x7fffffff,
            ) %
            _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.42,
          height: 1,
        ),
      ),
    );
  }
}

/// Sidebar entry: icon and label, or the icon alone (with a tooltip) when the
/// sidebar is a rail.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.rail,
    this.trailing,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final bool rail;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    Widget tile(bool hovered) => AnimatedContainer(
      duration: AudarTokens.fast,
      height: 40,
      padding: EdgeInsets.symmetric(horizontal: rail ? 0 : 12),
      decoration: BoxDecoration(
        color: selected
            ? c.chromeSelected
            : (hovered ? c.chromeHover : Colors.transparent),
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
      ),
      child: rail
          ? Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 19, color: selected ? c.ink : c.ink2),
                if (trailing != null)
                  Positioned(top: 7, right: 9, child: trailing!),
              ],
            )
          : Row(
              children: [
                Icon(icon, size: 19, color: selected ? c.ink : c.ink2),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AudarTokens.fsMd,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: c.ink,
                      letterSpacing: -0.15,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
    );
    final item = Hoverable(
      cursor: SystemMouseCursors.click,
      builder: (context, hovered) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: tile(hovered),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(rail ? 12 : 12, 0, rail ? 12 : 12, 3),
      child: rail
          ? Tooltip(message: label, preferBelow: false, child: item)
          : item,
    );
  }
}

/// Orange dot (the microphone is live) and timer next to "Meeting Notes"
/// while a meeting records; the dot alone on the rail.
class _RecordingBadge extends StatelessWidget {
  const _RecordingBadge({required this.recorder, required this.rail});
  final MeetingRecorder recorder;
  final bool rail;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        if (!recorder.isActive) return const SizedBox.shrink();
        final paused = recorder.phase == MeetingRecPhase.paused;
        return _LiveBadge(
          key: const Key('nav-recording'),
          color: paused ? c.muted2 : c.rec,
          time: formatRecordingTime(recorder.elapsed),
          rail: rail,
        );
      },
    );
  }
}

/// Orange dot and timer next to "Live Translation" while a session runs.
class _LiveTranslateBadge extends StatelessWidget {
  const _LiveTranslateBadge({required this.session, required this.rail});
  final LiveTranslateSession session;
  final bool rail;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.isActive) return const SizedBox.shrink();
        return _LiveBadge(
          key: const Key('nav-live-translate'),
          color: session.isPaused ? c.muted2 : c.rec,
          time: formatRecordingTime(session.elapsed),
          rail: rail,
        );
      },
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({
    super.key,
    required this.color,
    required this.time,
    required this.rail,
  });
  final Color color;
  final String time;
  final bool rail;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final dot = Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6),
        ],
      ),
    );
    if (rail) return dot;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: 5),
        Text(
          time,
          style: TextStyle(
            fontSize: AudarTokens.fsXs,
            color: c.muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
