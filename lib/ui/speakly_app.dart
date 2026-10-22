import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../app/app_services.dart';
import '../l10n/app_localizations.dart';
import 'pages/home_page.dart';
import 'pages/languages_page.dart';
import 'pages/settings_page.dart';
import 'pages/shortcuts_page.dart';

class SpeaklyApp extends StatelessWidget {
  const SpeaklyApp({super.key, required this.services});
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
          theme: ThemeData(colorSchemeSeed: const Color(0xFF3B5BDB), useMaterial3: true),
          darkTheme: ThemeData(
              colorSchemeSeed: const Color(0xFF3B5BDB), brightness: Brightness.dark, useMaterial3: true),
          home: HomeShell(services: services),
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
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.services.dictation.askGenspark.listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).askGensparkOpened)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final l = AppLocalizations.of(context);
    final pages = [
      HomePage(services: s),
      ShortcutsPage(hotkeys: s.hotkeys),
      LanguagesPage(settings: s.settings, systemLocale: s.systemLocale),
      SettingsPage(settings: s.settings, flow: s.flow),
    ];
    return Scaffold(
      body: Row(children: [
        NavigationRail(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          labelType: NavigationRailLabelType.all,
          destinations: [
            NavigationRailDestination(icon: const Icon(Icons.home_outlined), label: Text(l.navHome)),
            NavigationRailDestination(icon: const Icon(Icons.keyboard_outlined), label: Text(l.navShortcuts)),
            NavigationRailDestination(icon: const Icon(Icons.translate), label: Text(l.navLanguages)),
            NavigationRailDestination(icon: const Icon(Icons.settings_outlined), label: Text(l.navSettings)),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(child: pages[_index]),
      ]),
    );
  }
}
