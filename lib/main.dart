import 'dart:async';

import 'package:flutter/material.dart';

import 'app/app_services.dart';
import 'platform/platform_services.dart';
import 'ui/speakly_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // speakly://auth/callback must reach this executable for Audar sign-in.
  unawaited(registerUrlScheme());
  runApp(SpeaklyApp(services: AppServices.create()));
}
