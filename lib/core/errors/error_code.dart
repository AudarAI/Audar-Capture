import '../data/tables.g.dart' as tables;
import '../js_compat.dart';

/// Error codes shared with the backend (client 0–999, server ≥1000) (SPEC M-4).
abstract final class ErrorCode {
  static const success = 0;
  static const authInvalidHeader = 1;
  static const authInvalidCredentials = 2;
  static const authExpired = 3;
  static const authFailed403 = 4;
  static const connectionFailed = 100;
  static const connectionTimeout = 101;
  static const connectionClosed = 102;
  static const webSocketError = 103;
  static const networkError = 104;
  static const cancelled = 105;
  static const httpStatusError = 106;
  static const notConnected = 112;
  static const networkOffline = 113;
  static const voiceRecognitionFailed = 200;
  static const voiceNoAudioDetected = 201;
  static const voiceAudioTooShort = 202;
  static const voiceAudioTooLong = 203;
  static const voiceInvalidFormat = 204;
  static const voiceBufferEmpty = 205;
  static const voiceMicrophoneError = 206;
  static const voicePermissionDenied = 207;
  static const voiceCancelledBySystem = 208;
  static const voiceCancelledByUser = 209;
  static const sttSendRunMaxIterations = 211;
  static const sessionNotFound = 300;
  static const sessionExpired = 301;
  static const sessionTerminated = 302;
  static const sessionInvalidState = 303;
  static const invalidInput = 401;
  static const nativeModuleError = 501;
  static const fileSystemError = 502;
  static const permissionError = 503;
  static const internalError = 900;
  static const unknownError = 999;
  static const focusChanged = 1001;
  static const quotaExceeded = 7001;
}

class ErrorResponse {
  const ErrorResponse({
    required this.errorCode,
    required this.errorMsg,
    required this.errorMsgKey,
    required this.rawMsg,
    this.details,
  });

  final int errorCode;
  final String errorMsg;
  final String errorMsgKey;
  final String rawMsg;
  final Map<String, Object?>? details;

  Map<String, Object?> toJson() => {
    'errorCode': errorCode,
    'errorMsg': errorMsg,
    'errorMsgKey': errorMsgKey,
    'rawMsg': rawMsg,
    'details': details,
  };
}

String defaultErrorMessage(int code) =>
    tables.defaultErrorMessages[code] ?? tables.defaultErrorMessages[999]!;
String errorMessageKey(int code) =>
    tables.errorMessageKeys[code] ?? tables.errorMessageKeys[999]!;

/// Classifies a free-form error message by ordered substring rules. Returns
/// null for unmatched messages when [fallbackToInternal] is false.
int? mapErrorToCode(String message, [bool fallbackToInternal = true]) {
  final m = message.toLowerCase();
  bool has(String s) => m.contains(s);
  bool any(List<String> xs) => xs.any(has);

  if (any([
    'unexpected server response: 403',
    'authentication failed (403)',
    'auth_failed_403',
  ])) {
    return ErrorCode.authFailed403;
  }
  if (any([
    'error committing input audio buffer: buffer too small',
    'audio too short, please speak longer',
  ])) {
    return ErrorCode.voiceAudioTooShort;
  }
  if (any(['audio buffer empty', 'no audio detected, please try again'])) {
    return ErrorCode.voiceBufferEmpty;
  }
  if (has('authentication') || has('credential')) {
    if (has('expired')) return ErrorCode.authExpired;
    if (any(['invalid header', 'invalid authentication'])) {
      return ErrorCode.authInvalidHeader;
    }
    if (has('invalid credential')) return ErrorCode.authInvalidCredentials;
  }
  if (has('websocket connection')) {
    if (any(['timeout', 'timed out'])) return ErrorCode.connectionTimeout;
    if (has('closed')) return ErrorCode.connectionClosed;
    return ErrorCode.webSocketError;
  }
  if (any(['connection failed', 'failed to connect'])) {
    return ErrorCode.connectionFailed;
  }
  if (has('connection timeout')) return ErrorCode.connectionTimeout;
  if (has('connection closed')) return ErrorCode.connectionClosed;
  if (has('microphone permission denied')) {
    return ErrorCode.voicePermissionDenied;
  }
  if (any(['microphone error', 'microphone failed'])) {
    return ErrorCode.voiceMicrophoneError;
  }
  if (has('audio too long')) return ErrorCode.voiceAudioTooLong;
  if (has('invalid audio format')) return ErrorCode.voiceInvalidFormat;
  if (any(['voice recognition failed', 'recognition error'])) {
    return ErrorCode.voiceRecognitionFailed;
  }
  if (has('session not found')) return ErrorCode.sessionNotFound;
  if (has('session expired')) return ErrorCode.sessionExpired;
  if (any(['session terminated', 'session closed'])) {
    return ErrorCode.sessionTerminated;
  }
  if (has('session') && has('invalid')) return ErrorCode.sessionInvalidState;
  if (any(['native module', 'native error'])) {
    return ErrorCode.nativeModuleError;
  }
  if (any(['file system error', 'filesystem error'])) {
    return ErrorCode.fileSystemError;
  }
  if (has('permission denied') && !has('microphone')) {
    return ErrorCode.permissionError;
  }
  if (any(['network error', 'network failed'])) return ErrorCode.networkError;
  return fallbackToInternal ? ErrorCode.internalError : null;
}

/// Note: an unmatched message with
/// [fallbackToInternal] = false yields code 0 ("Success").
ErrorResponse createErrorResponse(
  String? message, [
  Map<String, Object?>? details,
  bool fallbackToInternal = true,
]) {
  final msg = message ?? '';
  if (jsTrim(msg).isEmpty) {
    return ErrorResponse(
      errorCode: 0,
      errorMsg: defaultErrorMessage(0),
      errorMsgKey: errorMessageKey(0),
      rawMsg: '',
      details: details,
    );
  }
  final code = mapErrorToCode(msg, fallbackToInternal) ?? ErrorCode.success;
  return ErrorResponse(
    errorCode: code,
    errorMsg: defaultErrorMessage(code),
    errorMsgKey: errorMessageKey(code),
    rawMsg: msg,
    details: details,
  );
}

ErrorResponse createErrorFromCode(
  int code, [
  String? customMsg,
  Map<String, Object?>? details,
]) {
  final msg = (customMsg != null && customMsg.isNotEmpty)
      ? customMsg
      : defaultErrorMessage(code);
  final key = errorMessageKey(code);
  return ErrorResponse(
    errorCode: code,
    errorMsg: msg,
    errorMsgKey: key,
    rawMsg: msg,
    details: {...?details, 'code': '$code', 'msgKey': key, 'msg': msg},
  );
}

int? _codeOf(Object? v) => v is int
    ? v
    : (v is ErrorResponse
          ? v.errorCode
          : (v is Map ? v['errorCode'] as int? : null));

bool _inRange(Object? v, int lo, int hi) {
  if (v == null) throw ArgumentError.notNull('error');
  final c = _codeOf(v);
  return c != null && c >= lo && c <= hi;
}

bool isAuthError(Object? v) => _inRange(v, 1, 99);
bool isConnectionError(Object? v) => _inRange(v, 100, 199);
bool isVoiceError(Object? v) => _inRange(v, 200, 299);
bool isSessionError(Object? v) => _inRange(v, 300, 399);
bool isFeedbackError(Object? v) => _inRange(v, 600, 699);

bool isCancelledError(Object? v) {
  if (!jsTruthy(v)) return false;
  return const {
    ErrorCode.cancelled,
    ErrorCode.voiceCancelledBySystem,
    ErrorCode.voiceCancelledByUser,
  }.contains(_codeOf(v));
}
