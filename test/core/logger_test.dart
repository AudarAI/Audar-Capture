import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/log/logger.dart';
import 'package:audar/platform/mic_capture.dart';

import '../support/test_home.dart';

void main() {
  test('records are formatted with level, tag and error', () {
    final r = LogRecord(
      DateTime(2026, 10, 22, 9, 5, 7, 42),
      LogLevel.warn,
      'mic',
      'no frames',
      'boom',
    );
    expect(r.format(), '2026-10-22 09:05:07.042 WARN  [mic] no frames | boom');
  });

  test('AppLog keeps a bounded ring buffer and honours minLevel', () {
    final log = AppLog.instance..clear();
    final saved = log.minLevel;
    addTearDown(
      () => log
        ..minLevel = saved
        ..clear(),
    );
    for (var i = 0; i < AppLog.capacity + 5; i++) {
      const Logger('t').info('m$i');
    }
    expect(log.recent.length, AppLog.capacity);
    expect(log.recent.first.message, 'm5');
    log.minLevel = LogLevel.warn;
    const Logger('t').debug('dropped');
    expect(log.recent.last.message, 'm${AppLog.capacity + 4}');
  });

  test('FileLogSink appends lines and rotates past maxBytes', () async {
    final dir = await Directory.systemTemp.createTemp('audar-log');
    addTearDown(() => deleteTempDir(dir));
    final sink = FileLogSink(dir, maxBytes: 200);
    for (var i = 0; i < 10; i++) {
      sink.write(
        LogRecord(DateTime(2026), LogLevel.info, 't', 'line $i ${'x' * 20}'),
      );
    }
    await sink.close();
    expect(File('${dir.path}/audar.1.log').existsSync(), isTrue);
    expect(sink.file.readAsStringSync(), contains('line 9'));
  });

  test('pcm16Level: silence is 0, full-scale tone is ~1', () {
    expect(pcm16Level(Uint8List(200)), 0);
    final b = ByteData(2000);
    for (var i = 0; i < 1000; i++) {
      b.setInt16(i * 2, (math.sin(i / 5) * 32000).round(), Endian.little);
    }
    expect(pcm16Level(b.buffer.asUint8List()), greaterThan(0.9));
  });
}
