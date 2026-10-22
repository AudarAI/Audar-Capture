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

/// Microphone capture. The original uses a native Opus encoder
/// (24 kHz mono, 24 kbps, 60 ms frames); see SPEC §0 for what is ported.
abstract interface class AudioCapture {
  String get codec;
  Stream<AudioFrame> start({String? deviceId});
  Future<void> stop();
}

class InsertResult {
  const InsertResult.ok()
      : success = true,
        errorCode = 0,
        reason = null;
  const InsertResult.failed(this.errorCode, [this.reason]) : success = false;
  final bool success;

  /// 1001 = focus changed while recognising (original native semantics).
  final int errorCode;
  final String? reason;
}

/// Puts recognised text into the focused application.
abstract interface class TextInserter {
  Future<InsertResult> insert(String text);
}

/// Global press/release events for configured hotkeys.
class HotkeyEvent {
  const HotkeyEvent(this.hotkeyId, {required this.pressed, this.timestampMs = 0});
  final String hotkeyId;
  final bool pressed;
  final int timestampMs;
}

abstract interface class GlobalHotkeys {
  Stream<HotkeyEvent> get events;
  Future<void> updateHotkeys(List<({String id, List<int> keyCodes, List<int> mouseButtons})> hotkeys);
}

/// Bridge to a native helper over a method channel. The Flutter side of the
/// contract is implemented; the macOS/Windows plugin code is not part of this
/// port, so calls degrade gracefully until one is provided.
class NativeBridge implements TextInserter, GlobalHotkeys {
  NativeBridge({MethodChannel? channel, EventChannel? events})
      : _channel = channel ?? const MethodChannel('speakly/native'),
        _events = events ?? const EventChannel('speakly/native/hotkeys');

  final MethodChannel _channel;
  final EventChannel _events;

  @override
  Future<InsertResult> insert(String text) async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('insertText', {'text': text});
      if (r?['success'] == true) return const InsertResult.ok();
      final data = r?['data'];
      return InsertResult.failed(
          data is Map ? (data['errorCode'] as int? ?? -1) : -1, data is Map ? data['reason'] as String? : null);
    } on MissingPluginException {
      return const InsertResult.failed(-1, 'native helper unavailable');
    }
  }

  @override
  Stream<HotkeyEvent> get events => _events.receiveBroadcastStream().map((e) {
        final m = (e as Map).cast<String, Object?>();
        return HotkeyEvent(m['id'] as String, pressed: m['pressed'] == true, timestampMs: m['ts'] as int? ?? 0);
      });

  @override
  Future<void> updateHotkeys(List<({String id, List<int> keyCodes, List<int> mouseButtons})> hotkeys) async {
    try {
      await _channel.invokeMethod('updateHotkeys', {
        'hotkeys': [
          for (final h in hotkeys)
            if (h.keyCodes.isNotEmpty || h.mouseButtons.isNotEmpty)
              {'id': h.id, 'keyCodes': h.keyCodes, 'mouseButtons': h.mouseButtons},
        ],
      });
    } on MissingPluginException {
      // No native helper: in-app hotkeys only.
    }
  }
}

/// Fallback inserter: copies the text to the clipboard and reports failure so
/// the UI shows the result card (mirrors the original's result-popup path).
class ClipboardInserter implements TextInserter {
  @override
  Future<InsertResult> insert(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    return const InsertResult.failed(-2, 'copied to clipboard');
  }
}

/// Deterministic PCM16 source (quiet sine) for demos and tests where no
/// native microphone plugin is present. 2048-sample chunks at 24 kHz, as in the
/// original's PCM fallback.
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
        bytes.setInt16(i * 2, (math.sin((phase + i) * 2 * math.pi * 220 / sampleRate) * 3000).round(), Endian.little);
      }
      phase += chunkSamples;
      ctl.add(AudioFrame(bytes.buffer.asUint8List(), level: 0.3 + 0.2 * math.sin(phase / 9000)));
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
    if (r.exitCode != 0) throw ProcessException(cmd, args, '${r.stderr}', r.exitCode);
  }
}

/// `speakly://…` links delivered to the app (cold start and while running).
abstract interface class DeepLinks {
  Stream<Uri> get links;
}

class AppLinksDeepLinks implements DeepLinks {
  @override
  // No plugin (tests, unsupported platform) just means no links.
  Stream<Uri> get links => AppLinks().uriLinkStream.handleError((Object _) {});
}

/// Custom URL scheme used for the SSO callback.
const urlScheme = 'speakly';
const _desktopFileName = 'ai.example.speakly.desktop';

/// Windows `reg add` invocations registering [urlScheme] for [exe] (per user).
List<List<String>> windowsUrlSchemeCommands(String exe) {
  const key = r'HKCU\Software\Classes\' + urlScheme;
  return [
    ['add', key, '/ve', '/d', 'URL:Speakly', '/f'],
    ['add', key, '/v', 'URL Protocol', '/d', '', '/f'],
    ['add', '$key\\shell\\open\\command', '/ve', '/d', '"$exe" "%1"', '/f'],
  ];
}

/// Linux desktop entry routing `x-scheme-handler/speakly` to [exe].
String linuxDesktopEntry(String exe) => '''
[Desktop Entry]
Type=Application
Name=Speakly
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
      final dir = Directory('${home ?? Platform.environment['HOME']}/.local/share/applications');
      final file = File('${dir.path}/$_desktopFileName');
      final entry = linuxDesktopEntry(exe);
      if (file.existsSync() && file.readAsStringSync() == entry) return null;
      dir.createSync(recursive: true);
      file.writeAsStringSync(entry);
      await exec('xdg-mime', ['default', _desktopFileName, 'x-scheme-handler/$urlScheme']);
      await exec('update-desktop-database', [dir.path]);
    }
    return null;
  } catch (e) {
    return e;
  }
}
