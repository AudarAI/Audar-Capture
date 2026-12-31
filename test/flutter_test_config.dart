import 'dart:async';

import 'package:app_links_platform_interface/app_links_platform_interface.dart';

/// Runs before every test file (`flutter test` looks this file up by name).
///
/// `AppServices.create` listens to the real sign-in link plugin unless a test
/// passes `deepLinks`. No plugin is registered under `flutter test`, so the
/// platform answers with a MissingPluginException some time later, and that
/// fails whichever test happens to be running by then. Tests get a plugin that
/// never receives a link instead.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AppLinksPlatform.instance = _NoAppLinks();
  await testMain();
}

class _NoAppLinks extends AppLinksPlatform {
  @override
  Stream<Uri> get uriLinkStream => StreamController<Uri>.broadcast().stream;
}
