import 'dart:async';
import 'dart:collection';

import '../../core/dictation/session_rules.dart';
import '../../core/errors/error_code.dart';
import '../../core/protocol/flow_tlv.dart';
import '../flow/flow_client.dart';
import 'recognition_session.dart';

enum RecognitionState { idle, preparing, connecting, ready, recognizing, reconnecting, completed, cancelled, error, destroyed }

enum AudioState { idle, initializing, streaming, stopped }

const terminalRecognitionStates = {
  RecognitionState.completed,
  RecognitionState.cancelled,
  RecognitionState.error,
  RecognitionState.destroyed,
};

/// `audio_format` sent in `init` and `start.context` (SPEC S-11).
Map<String, Object?> audioFormat(String codec) => {
      'encoding': codec == 'opus' ? 'opus' : 'pcm',
      'sample_rate': 24000,
      'channels': 1,
      'frame_duration_ms': 60,
      if (codec == 'opus') ...{'opus_frame_duration_ms': 60, 'opus_pre_skip_48k': 312},
    };

class RecognitionResult {
  const RecognitionResult({
    required this.text,
    required this.asr,
    required this.hasVoice,
    this.language,
    this.errorCode,
    this.errorMessage,
  });

  /// Text to insert: concatenated `insert` actions, or null when none came.
  final String? text;

  /// Raw ASR transcript from `transcription_complete` (or the last partial).
  final String? asr;
  final bool hasVoice;
  final String? language;
  final int? errorCode;
  final String? errorMessage;
}

class SttError implements Exception {
  SttError(this.code, [this.message = '']);
  final int code;
  final String message;
  @override
  String toString() => 'SttError($code${message.isEmpty ? '' : ': $message'})';
}

/// One dictation utterance on the flow socket (SPEC S-6..S-10).
class SttSession implements FlowSessionListener, RecognitionSession {
  SttSession({
    required this.client,
    required this.sessionId,
    required this.codec,
    this.audioSource = 'live',
    this.finishIdleTimeout = DictationTiming.finishIdle,
    this.finishMaxWait = DictationTiming.finishMax,
  });

  final FlowClient client;
  final String sessionId;
  final String codec;
  final String audioSource;
  final Duration finishIdleTimeout;
  final Duration finishMaxWait;

  /// Frames kept for replay after a reconnect: 45 s of 60 ms packets.
  static final int maxReplayFrames = (DictationTiming.sentAudioLookback.inMilliseconds / 60).ceil();

  RecognitionState _state = RecognitionState.idle;
  AudioState audioState = AudioState.idle;
  final _stateCtl = StreamController<RecognitionState>.broadcast();
  final _partialCtl = StreamController<String>.broadcast();
  final Queue<List<int>> _sent = Queue();
  final List<Map<String, Object?>> _actions = [];
  Map<String, Object?>? _context;
  bool _initSent = false, _startSent = false, _committed = false, _closeSent = false;
  bool quotaExceeded = false;
  bool _anyComputerAction = false;
  String? _asr, _lastPartial, _language;
  RecognitionState? _stateBeforeReconnect;
  Completer<RecognitionResult>? _finish;
  Timer? _idleTimer, _maxTimer;

  RecognitionState get state => _state;
  Stream<RecognitionState> get states => _stateCtl.stream;

  /// Cumulative partial transcripts (`transcription_delta`).
  @override
  Stream<String> get partials => _partialCtl.stream;
  bool get isTerminal => terminalRecognitionStates.contains(_state);

  void _setState(RecognitionState s) {
    if (_state == s) return;
    _state = s;
    if (!_stateCtl.isClosed) _stateCtl.add(s);
  }

  /// Opens the transport and sends `init` + `start` with [context].
  @override
  Future<void> start(Map<String, Object?> context) async {
    if (_state != RecognitionState.idle) throw StateError('start() called twice');
    _context = {...context, 'audio_format': audioFormat(codec), 'audio_source': audioSource};
    audioState = AudioState.initializing;
    _setState(RecognitionState.preparing);
    client.register(sessionId, this);
    _setState(RecognitionState.connecting);
    try {
      await client.ensureReady();
    } on FlowError catch (e) {
      _fail(e.code, e.message);
      rethrow;
    }
    if (client.isReady && !_startSent) _handshake();
  }

  void _handshake() {
    if (isTerminal) return;
    if (!_initSent) {
      client.sendEnvelope(sessionId, FlowMsg.init,
          {'target': 'stt', 'audio_source': audioSource, 'audio_format': audioFormat(codec)});
      _initSent = true;
    }
    client.sendEnvelope(sessionId, FlowMsg.forward, {'type': 'start', 'context': _context});
    _startSent = true;
    for (final f in _sent) {
      client.sendAudio(sessionId, f);
    }
    if (_committed) {
      client.sendEnvelope(sessionId, FlowMsg.forward, {'type': 'commit', 'data': <String, Object?>{}});
      _setState(RecognitionState.recognizing);
    } else {
      _setState(RecognitionState.ready);
    }
  }

  @override
  void sendAudio(List<int> frame) {
    if (isTerminal || _committed) return;
    if (audioState != AudioState.streaming) audioState = AudioState.streaming;
    _sent.add(frame);
    while (_sent.length > maxReplayFrames) {
      _sent.removeFirst();
    }
    if (_startSent && client.isReady) client.sendAudio(sessionId, frame);
  }

  /// Ends audio and waits for `finish` (30 s idle / 120 s total limits).
  @override
  Future<RecognitionResult> commitAndWait() {
    if (_finish != null) return _finish!.future;
    _finish = Completer<RecognitionResult>();
    audioState = AudioState.stopped;
    _committed = true;
    if (_startSent && client.isReady) {
      client.sendEnvelope(sessionId, FlowMsg.forward, {'type': 'commit', 'data': <String, Object?>{}});
      _setState(RecognitionState.recognizing);
    }
    _armIdleTimer();
    _maxTimer = Timer(finishMaxWait, () => _fail(ErrorCode.connectionTimeout, 'finish max wait exceeded'));
    return _finish!.future;
  }

  void _armIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(finishIdleTimeout, () => _fail(ErrorCode.connectionTimeout, 'no recognition activity'));
  }

  @override
  Future<void> cancel() async {
    if (isTerminal) return;
    if (_startSent && client.isReady) {
      client.sendEnvelope(sessionId, FlowMsg.forward, {'type': 'cancel', 'data': <String, Object?>{}});
    }
    _setState(RecognitionState.cancelled);
    _completeError(SttError(ErrorCode.voiceCancelledByUser));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    _sendClose();
  }

  void _sendClose([String reason = 'release']) {
    if (_closeSent) return;
    _closeSent = true;
    if (_startSent && client.isReady) {
      client.sendEnvelope(sessionId, FlowMsg.forward, {'type': 'close', 'reason': reason});
    }
  }

  @override
  Future<void> dispose() async {
    _sendClose();
    _idleTimer?.cancel();
    _maxTimer?.cancel();
    client.unregister(sessionId);
    if (!isTerminal) _setState(RecognitionState.destroyed);
    _completeError(SttError(ErrorCode.sessionTerminated));
    await _stateCtl.close();
    await _partialCtl.close();
  }

  // ---------------------------------------------------------------- inbound
  @override
  void onTransportReady() {
    if (isTerminal || _closeSent) return;
    if (_state == RecognitionState.reconnecting || !_startSent) {
      _startSent = false;
      _handshake();
    }
  }

  @override
  void onTransportLost(int code) {
    if (isTerminal || _closeSent) return;
    if (code >= 4000 && code < 5000) {
      _fail(code, 'transport closed by server');
      return;
    }
    _stateBeforeReconnect ??= _state;
    _initSent = false;
    _setState(RecognitionState.reconnecting);
  }

  @override
  void onEnvelope(String name, Object payload) {
    final p = payload is Map ? payload : const {};
    switch (name) {
      case FlowMsg.initAck:
        return;
      case FlowMsg.error:
        _fail(ErrorCode.voiceRecognitionFailed, '${p['msg'] ?? ''}');
        return;
      case FlowMsg.forward:
        _onForward(p['type'] as String?, p['data'] is Map ? p['data'] as Map : const {});
    }
  }

  void _onForward(String? type, Map data) {
    switch (type) {
      case 'transcription_delta':
        _armIfWaiting();
        final t = data['text'];
        if (t is String) {
          _lastPartial = t;
          if (!_partialCtl.isClosed) _partialCtl.add(t);
        }
      case 'transcription_complete':
        _armIfWaiting();
        _asr = data['text'] as String?;
        _language = data['language'] as String?;
      case 'computer':
        if (quotaExceeded) return;
        _anyComputerAction = true;
        for (final a in (data['actions'] as List?) ?? const []) {
          if (a is Map) _actions.add(a.cast<String, Object?>());
        }
      case 'finish':
        _onFinish(data);
      case 'error':
        if ('${data['code']}' == '${ErrorCode.quotaExceeded}') quotaExceeded = true;
        // ERROR is transient; a server-reported error ends the session CANCELLED.
        _fail(int.tryParse('${data['code']}') ?? ErrorCode.voiceRecognitionFailed, '${data['msg'] ?? ''}',
            via: RecognitionState.error, finalState: RecognitionState.cancelled);
    }
  }

  void _armIfWaiting() {
    if (_finish != null) _armIdleTimer();
  }

  void _onFinish(Map data) {
    final code = (data['error_code'] as num?)?.toInt();
    if (code != null && code != 0) {
      _fail(code, '${data['error_msg'] ?? ''}');
      return;
    }
    _setState(RecognitionState.completed);
    _idleTimer?.cancel();
    _maxTimer?.cancel();
    final hasVoice = _anyComputerAction || data['has_voice'] == true;
    if (_finish case final f? when !f.isCompleted) {
      f.complete(RecognitionResult(
          text: finalInsertedText(_actions), asr: _asr ?? _lastPartial, hasVoice: hasVoice, language: _language));
    }
  }

  void _fail(int code, String message,
      {RecognitionState? via, RecognitionState finalState = RecognitionState.error}) {
    if (isTerminal) return;
    _idleTimer?.cancel();
    _maxTimer?.cancel();
    if (via != null) _setState(via);
    _setState(finalState);
    _completeError(SttError(code, message));
  }

  void _completeError(Object e) {
    if (_finish case final f? when !f.isCompleted) f.completeError(e);
  }
}
