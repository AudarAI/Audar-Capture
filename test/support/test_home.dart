import 'dart:io';

import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// A temporary stand-in for `~/.audar`, deleted when the test ends.
///
/// `AppServices.create` puts meetings, live translations, clipboard history
/// and the on-device models under the real home folder when a test leaves
/// them out. Widget tests pass these instead, so they never read or write the
/// developer's own data and do not depend on what is installed there.
class TestHome {
  TestHome() : root = Directory.systemTemp.createTempSync('audar-home-') {
    addTearDown(() {
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // A file may still be open on Windows; the system cleans temp up.
      }
    });
  }

  final Directory root;

  Directory get meetings => Directory('${root.path}/meetings');
  Directory get liveTranslate => Directory('${root.path}/live-translate');
  Directory get clipboard => Directory('${root.path}/clipboard');

  /// The real manager over an empty folder: nothing is installed.
  EdgeModelManager edge() =>
      EdgeModelManager(root: Directory('${root.path}/on-device'));
}

/// Deletes [dir], first waiting up to two seconds for files that are still
/// being closed: a `dispose()` closes its files without waiting, and Windows
/// cannot delete a file that is open. A file left open for good still fails.
Future<void> deleteTempDir(Directory dir) async {
  for (var attempt = 0; ; attempt++) {
    try {
      dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      if (attempt >= 40) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
