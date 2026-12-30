import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app/app_services.dart';
import 'core/log/logger.dart';
import 'platform/platform_services.dart';
import 'ui/audar_app.dart';

const _log = Logger('app');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final version = await _appVersion();
  _initLogging(version);
  // audar://auth/callback must reach this executable for Audar sign-in.
  unawaited(
    registerUrlScheme().then((e) {
      if (e != null) _log.warn('URL scheme registration failed', e);
    }),
  );
  runApp(AudarApp(services: AppServices.create(appVersion: version)));
}

/// The version from the app bundle (pubspec's `version`), so the log, the
/// tray and the speech service see what was actually built.
Future<String> _appVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.version.isEmpty ? 'unknown' : info.version;
  } catch (_) {
    return 'unknown';
  }
}

void _initLogging(String appVersion) {
  final log = AppLog.instance;
  final dir = AppServices.defaultLogDir();
  log
    ..logDir = dir
    ..addSink(ConsoleLogSink())
    ..addSink(FileLogSink(dir));
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    _log.error('Flutter error: ${d.exceptionAsString()}', null, d.stack);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    _log.error('uncaught error', e, st);
    return true;
  };
  _log.info(
    'Audar Capture $appVersion starting on ${Platform.operatingSystem} ${Platform.operatingSystemVersion}; '
    'logs in ${dir.path}',
  );
}
