import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;

import '../core/log/logger.dart';

const _log = Logger('file-dialogs');

/// Open / save panels used by Meeting Notes (import and export).
abstract interface class FileDialogs {
  /// Path of the chosen file, or null when cancelled.
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  });

  /// Where to write [suggestedName], or null when cancelled.
  Future<String?> saveLocation({required String suggestedName, String? title});
}

/// Native panels via `file_selector`. If the plugin is missing (tests, an
/// unsupported platform) saving falls back to the Downloads folder and
/// opening returns null.
class NativeFileDialogs implements FileDialogs {
  const NativeFileDialogs();

  @override
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  }) async {
    try {
      final f = await fs.openFile(
        acceptedTypeGroups: [
          fs.XTypeGroup(label: label, extensions: extensions),
        ],
      );
      return f?.path;
    } catch (e) {
      _log.warn('open panel unavailable: $e');
      return null;
    }
  }

  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? title,
  }) async {
    try {
      final loc = await fs.getSaveLocation(
        suggestedName: suggestedName,
        confirmButtonText: title,
      );
      return loc?.path;
    } catch (e) {
      _log.warn('save panel unavailable, using Downloads: $e');
      return uniquePath(downloadsDirectory(), suggestedName);
    }
  }
}

Directory downloadsDirectory() {
  final home =
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.systemTemp.path;
  final d = Directory('$home${Platform.pathSeparator}Downloads');
  return d.existsSync() ? d : Directory(home);
}

/// `dir/name.ext`, or `dir/name (2).ext`, … if taken.
String uniquePath(Directory dir, String name) {
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  var path = '${dir.path}${Platform.pathSeparator}$name';
  for (var n = 2; File(path).existsSync(); n++) {
    path = '${dir.path}${Platform.pathSeparator}$stem ($n)$ext';
  }
  return path;
}

/// Same rule as the meeting exporter: `\/:*?"<>|` and CR/LF/tab become
/// spaces, whitespace collapses, at most 120 characters; [fallback] if empty.
String sanitizeFilename(String name, String fallback) {
  final s = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final cut = s.length > 120 ? s.substring(0, 120).trim() : s;
  return cut.isEmpty ? fallback : cut;
}
