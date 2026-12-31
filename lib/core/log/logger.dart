import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:io';

enum LogLevel { debug, info, warn, error }

class LogRecord {
  LogRecord(
    this.time,
    this.level,
    this.tag,
    this.message, [
    this.error,
    this.stack,
  ]);
  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;
  final Object? error;
  final StackTrace? stack;

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// `2026-10-22 13:04:05.123 INFO  [dictation] message`
  String format() {
    final t = time;
    final ms = t.millisecond.toString().padLeft(3, '0');
    final ts =
        '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}.$ms';
    final b = StringBuffer(
      '$ts ${level.name.toUpperCase().padRight(5)} [$tag] $message',
    );
    if (error != null) b.write(' | $error');
    if (stack != null) b.write('\n$stack');
    return b.toString();
  }
}

/// Destination for log records (console, file, …).
abstract interface class LogSink {
  void write(LogRecord r);
  Future<void> close();
}

/// Writes to the debug console / DevTools.
class ConsoleLogSink implements LogSink {
  @override
  void write(LogRecord r) {
    developer.log(
      r.message,
      time: r.time,
      name: 'audar.${r.tag}',
      level: switch (r.level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warn => 900,
        LogLevel.error => 1000,
      },
      error: r.error,
      stackTrace: r.stack,
    );
    // developer.log is invisible in `flutter run` stdout; mirror there too.
    stdout.writeln(r.format());
  }

  @override
  Future<void> close() async {}
}

/// Appends to `<dir>/audar.log`, rotating to `audar.1.log` past [maxBytes].
/// Writes are synchronous so lines survive a crash and rotation can't race.
class FileLogSink implements LogSink {
  FileLogSink(this.dir, {this.maxBytes = 2 * 1024 * 1024});
  final Directory dir;
  final int maxBytes;
  RandomAccessFile? _out;

  File get file => File('${dir.path}/audar.log');

  RandomAccessFile _open() {
    if (_out case final o?) return o;
    dir.createSync(recursive: true);
    return _out = file.openSync(mode: FileMode.append);
  }

  @override
  void write(LogRecord r) {
    try {
      final out = _open()..writeStringSync('${r.format()}\n');
      if (out.positionSync() > maxBytes) _rotate();
    } catch (_) {
      // Logging must never take the app down.
    }
  }

  void _rotate() {
    _out?.closeSync();
    _out = null;
    final backup = File('${dir.path}/audar.1.log');
    if (backup.existsSync()) backup.deleteSync();
    file.renameSync(backup.path);
  }

  @override
  Future<void> close() async {
    _out?.closeSync();
    _out = null;
  }
}

/// Process-wide log hub: fans records out to sinks and keeps the most recent
/// ones in memory for the in-app log viewer.
class AppLog {
  AppLog._();
  static final instance = AppLog._();

  static const capacity = 1000;

  LogLevel minLevel = LogLevel.debug;
  final List<LogSink> _sinks = [];
  final _recent = ListQueue<LogRecord>();
  final _ctl = StreamController<LogRecord>.broadcast();

  /// Directory of the file sink, if one is installed.
  Directory? logDir;

  Iterable<LogRecord> get recent => _recent;
  Stream<LogRecord> get records => _ctl.stream;

  void addSink(LogSink s) => _sinks.add(s);

  void add(LogRecord r) {
    if (r.level.index < minLevel.index) return;
    _recent.addLast(r);
    while (_recent.length > capacity) {
      _recent.removeFirst();
    }
    for (final s in _sinks) {
      s.write(r);
    }
    if (!_ctl.isClosed) _ctl.add(r);
  }

  void clear() => _recent.clear();

  Future<void> close() async {
    for (final s in _sinks) {
      await s.close();
    }
    _sinks.clear();
  }
}

/// Tagged logger: `const Logger('dictation').info('started')`.
class Logger {
  const Logger(this.tag);
  final String tag;

  void _log(LogLevel l, String msg, [Object? e, StackTrace? st]) =>
      AppLog.instance.add(LogRecord(DateTime.now(), l, tag, msg, e, st));

  void debug(String msg) => _log(LogLevel.debug, msg);
  void info(String msg) => _log(LogLevel.info, msg);
  void warn(String msg, [Object? e, StackTrace? st]) =>
      _log(LogLevel.warn, msg, e, st);
  void error(String msg, [Object? e, StackTrace? st]) =>
      _log(LogLevel.error, msg, e, st);
}
