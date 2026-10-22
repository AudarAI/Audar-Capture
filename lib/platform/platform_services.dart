import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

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
