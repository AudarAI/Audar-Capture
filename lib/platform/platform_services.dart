import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';

/// One captured audio packet: an Opus packet (60 ms) or a PCM16 chunk.
class AudioFrame {
  const AudioFrame(this.data, {this.level = 0});
  final Uint8List data;

  /// 0..1 loudness used for the FloatBar meter.
  final double level;
}

/// Microphone capture (24 kHz mono PCM16); see SPEC §0 for the native
/// encoder status.
abstract interface class AudioCapture {
  String get codec;
  Stream<AudioFrame> start({String? deviceId});
  Future<void> stop();
}

class InsertResult {
  const InsertResult.ok() : success = true, errorCode = 0, reason = null;
  const InsertResult.failed(this.errorCode, [this.reason]) : success = false;
  final bool success;

  /// 1001 = focus changed while recognising.
  final int errorCode;
  final String? reason;
}

/// Puts recognised text into the focused application.
abstract interface class TextInserter {
  Future<InsertResult> insert(String text);
}

/// Native text insertion over `audar/native` (macos/Runner/TextInsertion.swift:
/// clipboard paste into the frontmost app). Without the plugin it reports a
/// failure. Global hotkeys live in global_hotkeys.dart.
class NativeBridge implements TextInserter {
  NativeBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/native');

  final MethodChannel _channel;

  @override
  Future<InsertResult> insert(String text) async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('insertText', {
        'text': text,
      });
      if (r?['success'] == true) return const InsertResult.ok();
      final data = r?['data'];
      return InsertResult.failed(
        data is Map ? (data['errorCode'] as int? ?? -1) : -1,
        data is Map ? data['reason'] as String? : null,
      );
    } on MissingPluginException {
      return const InsertResult.failed(-1, 'native helper unavailable');
    } on PlatformException catch (e) {
      return InsertResult.failed(-1, e.message ?? e.code);
    }
  }
}

/// Tries [primary] (the native paste on macOS); when it fails, [fallback]
/// runs and its result is reported, so the text still ends up on the
/// clipboard with the result card shown.
class FallbackInserter implements TextInserter {
  const FallbackInserter(this.primary, this.fallback);
  final TextInserter primary;
  final TextInserter fallback;

  /// Native paste on macOS, clipboard only elsewhere.
  static TextInserter forCurrentPlatform() => Platform.isMacOS
      ? FallbackInserter(NativeBridge(), ClipboardInserter())
      : ClipboardInserter();

  @override
  Future<InsertResult> insert(String text) async {
    final r = await primary.insert(text);
    return r.success ? r : fallback.insert(text);
  }
}

/// Fallback inserter: copies the text to the clipboard and reports failure so
/// the UI shows the result card.
class ClipboardInserter implements TextInserter {
  @override
  Future<InsertResult> insert(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    return const InsertResult.failed(-2, 'copied to clipboard');
  }
}

/// Deterministic PCM16 source (quiet sine) for demos and tests where no
/// native microphone plugin is present. 2048-sample chunks at 24 kHz.
class SyntheticPcmCapture implements AudioCapture {
  SyntheticPcmCapture({this.chunkSamples = 2048, this.sampleRate = 24000});
  final int chunkSamples;
  final int sampleRate;
  Timer? _timer;
  StreamController<AudioFrame>? _ctl;

  @override
  String get codec => 'pcm';

  @override
  Stream<AudioFrame> start({String? deviceId}) {
    final ctl = _ctl = StreamController<AudioFrame>();
    var phase = 0;
    final period = Duration(microseconds: chunkSamples * 1000000 ~/ sampleRate);
    _timer = Timer.periodic(period, (_) {
      final bytes = ByteData(chunkSamples * 2);
      for (var i = 0; i < chunkSamples; i++) {
        bytes.setInt16(
          i * 2,
          (math.sin((phase + i) * 2 * math.pi * 220 / sampleRate) * 3000)
              .round(),
          Endian.little,
        );
      }
      phase += chunkSamples;
      ctl.add(
        AudioFrame(
          bytes.buffer.asUint8List(),
          level: 0.3 + 0.2 * math.sin(phase / 9000),
        ),
      );
    });
    return ctl.stream;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    // Not awaited: close() never completes once the listener has cancelled.
    unawaited(_ctl?.close());
    _ctl = null;
  }
}

// ------------------------------------------------------------ URLs & links

/// Opens a URL in the user's default browser.
abstract interface class UrlOpener {
  Future<void> open(Uri url);
}

class SystemUrlOpener implements UrlOpener {
  const SystemUrlOpener();

  @override
  Future<void> open(Uri url) async {
    final (cmd, args) = Platform.isMacOS
        ? ('open', [url.toString()])
        // rundll32 takes the URL verbatim; `cmd /c start` would split it at `&`.
        : Platform.isWindows
        ? ('rundll32', ['url.dll,FileProtocolHandler', url.toString()])
        : ('xdg-open', [url.toString()]);
    final r = await Process.run(cmd, args);
    if (r.exitCode != 0) {
      throw ProcessException(cmd, args, '${r.stderr}', r.exitCode);
    }
  }
}

/// Opens files with their default app, or shows them in the file manager.
abstract interface class FileOpener {
  /// False when it could not (a path is missing, or the command failed).
  Future<bool> open(List<String> paths);
  Future<bool> reveal(List<String> paths);
}

class SystemFileOpener implements FileOpener {
  const SystemFileOpener();

  Future<bool> _run(List<String> paths, {required bool reveal}) async {
    if (paths.isEmpty ||
        !paths.every(
          (p) => FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound,
        )) {
      return false;
    }
    final List<(String, List<String>)> cmds = Platform.isMacOS
        ? [
            ('open', [if (reveal) '-R', ...paths]),
          ]
        : Platform.isWindows
        ? [
            for (final p in paths)
              reveal
                  ? ('explorer', ['/select,', p])
                  : ('rundll32', ['url.dll,FileProtocolHandler', p]),
          ]
        : [
            for (final p in paths)
              ('xdg-open', [reveal ? File(p).parent.path : p]),
          ];
    try {
      var ok = true;
      for (final (cmd, args) in cmds) {
        final r = await Process.run(cmd, args);
        // explorer's exit code is 1 even when it worked.
        if (r.exitCode != 0 && cmd != 'explorer') ok = false;
      }
      return ok;
    } on ProcessException {
      return false;
    }
  }

  @override
  Future<bool> open(List<String> paths) => _run(paths, reveal: false);

  @override
  Future<bool> reveal(List<String> paths) => _run(paths, reveal: true);
}

class NoFileOpener implements FileOpener {
  const NoFileOpener();
  @override
  Future<bool> open(List<String> paths) async => false;
  @override
  Future<bool> reveal(List<String> paths) async => false;
}

/// `audar://…` links delivered to the app (cold start and while running).
abstract interface class DeepLinks {
  Stream<Uri> get links;
}

class AppLinksDeepLinks implements DeepLinks {
  @override
  // No plugin (tests, unsupported platform) just means no links.
  Stream<Uri> get links => AppLinks().uriLinkStream.handleError((Object _) {});
}

/// Custom URL scheme used for the SSO callback.
const urlScheme = 'audar';
const _desktopFileName = 'com.audarai.audar.desktop';

/// Windows `reg add` invocations registering [urlScheme] for [exe] (per user).
List<List<String>> windowsUrlSchemeCommands(String exe) {
  const key = r'HKCU\Software\Classes\' + urlScheme;
  return [
    ['add', key, '/ve', '/d', 'URL:Audar Capture', '/f'],
    ['add', key, '/v', 'URL Protocol', '/d', '', '/f'],
    ['add', '$key\\shell\\open\\command', '/ve', '/d', '"$exe" "%1"', '/f'],
  ];
}

/// Linux desktop entry routing `x-scheme-handler/audar` to [exe].
String linuxDesktopEntry(String exe) =>
    '''
[Desktop Entry]
Type=Application
Name=Audar Capture
Exec="$exe" %u
Terminal=false
NoDisplay=true
MimeType=x-scheme-handler/$urlScheme;
''';

/// Registers [urlScheme] with the OS for this executable. Idempotent and
/// best-effort: failures are returned, never thrown. macOS needs nothing here
/// (`CFBundleURLTypes` in Info.plist).
Future<Object?> registerUrlScheme({
  String? executable,
  String? home,
  Future<ProcessResult> Function(String cmd, List<String> args)? run,
}) async {
  final exe = executable ?? Platform.resolvedExecutable;
  final exec = run ?? Process.run;
  try {
    if (Platform.isWindows) {
      for (final args in windowsUrlSchemeCommands(exe)) {
        await exec('reg', args);
      }
    } else if (Platform.isLinux) {
      final dir = Directory(
        '${home ?? Platform.environment['HOME']}/.local/share/applications',
      );
      final file = File('${dir.path}/$_desktopFileName');
      final entry = linuxDesktopEntry(exe);
      if (file.existsSync() && file.readAsStringSync() == entry) return null;
      dir.createSync(recursive: true);
      file.writeAsStringSync(entry);
      await exec('xdg-mime', [
        'default',
        _desktopFileName,
        'x-scheme-handler/$urlScheme',
      ]);
      await exec('update-desktop-database', [dir.path]);
    }
    return null;
  } catch (e) {
    return e;
  }
}
