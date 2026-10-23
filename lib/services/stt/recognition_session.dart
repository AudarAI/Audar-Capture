class RecognitionResult {
  const RecognitionResult({
    required this.text,
    required this.asr,
    required this.hasVoice,
    this.language,
    this.errorCode,
    this.errorMessage,
  });

  /// Text to insert, or null when none came.
  final String? text;

  /// Raw ASR transcript.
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

/// One utterance against the speech backend (`AudarSttSession`, Audar realtime WS).
abstract interface class RecognitionSession {
  /// Live transcript, each event being the full text so far (replace, not append).
  Stream<String> get partials;

  /// Opens the backend session with the dictation [context].
  Future<void> start(Map<String, Object?> context);

  /// One captured audio frame in the session's input codec.
  void sendAudio(List<int> frame);

  /// Ends audio and resolves with the text to insert; throws [SttError].
  Future<RecognitionResult> commitAndWait();

  Future<void> cancel();

  Future<void> dispose();
}
