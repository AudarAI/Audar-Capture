import 'package:record/record.dart';

import '../core/log/logger.dart';

const _log = Logger('microphones');

/// One audio input. [id] is the `record` plugin's device id (on macOS
/// `AVCaptureDevice.uniqueID`, the id the tray menu and `MicChannel` use).
typedef MicrophoneDevice = ({String id, String label});

/// Lists the audio inputs the user can choose from.
abstract interface class MicrophoneDevices {
  /// The inputs right now; empty when none are found or listing fails.
  Future<List<MicrophoneDevice>> list();
}

/// Inputs as the `record` plugin sees them, so the ids match what
/// [AudioRecorder] and the native microphone accept.
///
/// Listing wakes every audio driver and can take a few seconds on a cold
/// start, so it only runs when asked (never at startup).
class RecordMicrophoneDevices implements MicrophoneDevices {
  RecordMicrophoneDevices({AudioRecorder Function()? recorder})
    : _newRecorder = recorder ?? AudioRecorder.new;
  final AudioRecorder Function() _newRecorder;

  @override
  Future<List<MicrophoneDevice>> list() async {
    AudioRecorder? rec;
    try {
      rec = _newRecorder();
      final devices = await rec.listInputDevices();
      return [for (final d in devices) (id: d.id, label: d.label)];
    } catch (e) {
      _log.warn('could not list input devices', e);
      return const [];
    } finally {
      try {
        await rec?.dispose();
      } catch (_) {
        // Nothing to release.
      }
    }
  }
}

/// No device list (tests, or a platform without one): only "Auto-detect".
class NoMicrophoneDevices implements MicrophoneDevices {
  const NoMicrophoneDevices();
  @override
  Future<List<MicrophoneDevice>> list() async => const [];
}
