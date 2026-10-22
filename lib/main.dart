import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'app/app_services.dart';
import 'core/log/logger.dart';
import 'platform/platform_services.dart';
import 'ui/speakly_app.dart';

const _log = Logger('app');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _initLogging();
  // speakly://auth/callback must reach this executable for Audar sign-in.
  unawaited(registerUrlScheme().then((e) {
    if (e != null) _log.warn('URL scheme registration failed', e);
  }));
  runApp(SpeaklyApp(services: AppServices.create()));
}

void _initLogging() {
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
  _log.info('Speakly $appVersion starting on ${Platform.operatingSystem} ${Platform.operatingSystemVersion}; '
      'logs in ${dir.path}');
}
