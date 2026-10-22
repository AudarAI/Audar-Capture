import 'package:flutter/material.dart';

import 'app/app_services.dart';
import 'ui/speakly_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SpeaklyApp(services: AppServices.create()));
}
