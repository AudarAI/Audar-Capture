import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'scroll_stitch.dart';

/// A [StitchEngine] on its own isolate: a
/// frame can take a pixel scan of the whole overlap, which must not stall the
/// UI. Requests are answered in order.
class ScrollStitchWorker {
  ScrollStitchWorker._(this._isolate, this._requests, this._replies);

  final Isolate _isolate;
  final SendPort _requests;
  final ReceivePort _replies;
  final _pending = <int, Completer<Object?>>{};
  int _next = 0;
  bool _disposed = false;

  static Future<ScrollStitchWorker> spawn() async {
    final replies = ReceivePort();
    final isolate = await Isolate.spawn(
      _main,
      replies.sendPort,
      debugName: 'scroll-stitch',
    );
    final ready = Completer<SendPort>();
    late final ScrollStitchWorker worker;
    replies.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m is List && m.length == 2) {
        worker._pending.remove(m[0])?.complete(m[1]);
      }
    });
    worker = ScrollStitchWorker._(isolate, await ready.future, replies);
    return worker;
  }

  Future<Object?> _ask(List<Object?> request) {
    if (_disposed) return Future.value();
    final id = _next++;
    final c = _pending[id] = Completer<Object?>();
    _requests.send([id, ...request]);
    return c.future;
  }

  /// Feeds a frame of 4-byte pixels; the engine's status, or null once
  /// disposed.
  Future<StitchStatus?> submit(int width, int height, Uint8List pixels) async {
    final m = await _ask([
      'frame',
      width,
      height,
      TransferableTypedData.fromList([pixels]),
    ]);
    return m is Map ? _status(m.cast<String, Object?>()) : null;
  }

  /// Writes the finished image's raw pixels (the rows that can be encoded)
  /// to [path]; null when there is nothing to write.
  Future<({int width, int height})?> finish(String path) async {
    final m = await _ask(['finish', path]);
    return m is List ? (width: m[0] as int, height: m[1] as int) : null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _isolate.kill(priority: Isolate.immediate);
    _replies.close();
    for (final c in _pending.values) {
      c.complete(null);
    }
    _pending.clear();
  }

  static StitchStatus _status(Map<String, Object?> m) => StitchStatus(
    outcome: m['outcome'] as String,
    width: m['width'] as int,
    height: m['height'] as int,
    frameCount: m['frameCount'] as int,
    stitchedCount: m['stitchedCount'] as int,
    direction: m['direction'] as String,
    displacement: m['displacement'] as int?,
    stickyHeader: m['stickyHeader'] as int,
    stickyFooter: m['stickyFooter'] as int,
    tooFast: m['tooFast'] as bool,
    autoStop: m['autoStop'] as bool,
  );

  static void _main(SendPort replies) {
    final requests = ReceivePort();
    replies.send(requests.sendPort);
    final engine = StitchEngine();
    requests.listen((m) {
      final r = m as List;
      final id = r[0] as int;
      switch (r[1]) {
        case 'frame':
          final pixels = (r[4] as TransferableTypedData)
              .materialize()
              .asUint8List();
          replies.send([
            id,
            engine
                .submitFrame(StitchPlane(r[2] as int, r[3] as int, pixels))
                .toJson(),
          ]);
        case 'finish':
          replies.send([id, _write(engine.canvas, r[2] as String)]);
      }
    });
  }

  static List<int>? _write(StitchCanvas? canvas, String path) {
    if (canvas == null || canvas.height == 0) return null;
    // A frame can push the image past the limit: keep what fits.
    final rows = encodableRows(canvas.width, canvas.height);
    if (rows == 0) return null;
    final f = File(path).openSync(mode: FileMode.write);
    try {
      var left = rows * canvas.width * 4;
      for (final block in canvas.blocks) {
        if (left <= 0) break;
        final n = block.data.length < left ? block.data.length : left;
        f.writeFromSync(block.data, 0, n);
        left -= n;
      }
    } finally {
      f.closeSync();
    }
    return [canvas.width, rows];
  }
}
