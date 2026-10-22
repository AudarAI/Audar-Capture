import 'stt_session.dart';

/// One utterance against a speech backend. Implemented by [SttSession]
/// (Genspark flow protocol) and `AudarSttSession` (Audar realtime WS).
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
