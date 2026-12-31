import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../core/log/logger.dart';

const _log = Logger('diarizer');

/// Speaker probabilities for consecutive 80 ms frames, starting at frame
/// [start] of the session. Each row has one probability per speaker slot.
class DiarizerFrames {
  const DiarizerFrames(this.start, this.probs);
  final int start;
  final List<List<double>> probs;
}

/// One live diarization session: audio in, speaker activity out.
abstract interface class DiarizerSession {
  /// Frames as the model decides them (about 1 s behind the audio).
  Stream<DiarizerFrames> get frames;

  /// s16le 16 kHz mono.
  void add(Uint8List pcm);

  /// Processes what is left and completes when the last frames arrived.
  Future<void> finish();

  Future<void> close();
}

/// Opens [DiarizerSession]s against the local speaker service.
typedef DiarizerConnector = Future<DiarizerSession> Function();

/// The speaker service's `/stream` WebSocket.
class WsDiarizerSession implements DiarizerSession {
  WsDiarizerSession._(this._ws) {
    _sub = _ws.listen(
      (m) {
        if (m is! String) return;
        final j = jsonDecode(m) as Map<String, Object?>;
        switch (j['type']) {
          case 'frames':
            final rows = [
              for (final r in (j['probs'] as List? ?? const []))
                [for (final v in r as List) (v as num).toDouble()],
            ];
            if (!_frames.isClosed) {
              _frames.add(
                DiarizerFrames((j['start'] as num?)?.toInt() ?? 0, rows),
              );
            }
          case 'done':
            if (!(_done?.isCompleted ?? true)) _done!.complete();
        }
      },
      onError: (Object e, StackTrace st) {
        _log.warn('stream error', e, st);
        if (!_frames.isClosed) _frames.addError(e, st);
      },
      onDone: () {
        _log.info('stream closed (${_ws.closeCode})');
        if (!(_done?.isCompleted ?? true)) _done!.complete();
        if (!_frames.isClosed) {
          if (!_finishing) {
            _frames.addError(
              const SocketException('the speaker service closed the stream'),
            );
          }
          unawaited(_frames.close());
        }
      },
    );
  }

  /// Connects to `ws://127.0.0.1:<port>/stream` once the service is up.
  static Future<WsDiarizerSession> connect(Uri base) async {
    final ws = await WebSocket.connect(
      base.replace(scheme: 'ws', path: '/stream').toString(),
    ).timeout(const Duration(seconds: 10));
    ws.pingInterval = const Duration(seconds: 15);
    return WsDiarizerSession._(ws);
  }

  final WebSocket _ws;
  late final StreamSubscription<Object?> _sub;
  final _frames = StreamController<DiarizerFrames>();
  Completer<void>? _done;
  bool _finishing = false;

  @override
  Stream<DiarizerFrames> get frames => _frames.stream;

  @override
  void add(Uint8List pcm) {
    if (_finishing || _ws.readyState != WebSocket.open) return;
    _ws.add(pcm);
  }

  @override
  Future<void> finish() async {
    if (_finishing) return _done?.future;
    _finishing = true;
    if (_ws.readyState != WebSocket.open) return;
    final done = _done = Completer<void>();
    _ws.add(jsonEncode({'type': 'flush'}));
    await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
  }

  @override
  Future<void> close() async {
    _finishing = true;
    await _ws
        .close(WebSocketStatus.normalClosure)
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    // Not awaited: once the listener has gone these never need to finish.
    unawaited(_sub.cancel());
    if (!_frames.isClosed) unawaited(_frames.close());
  }
}
