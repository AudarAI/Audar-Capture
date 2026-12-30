import AVFoundation
import CoreAudio
import FlutterMacOS

/// A microphone event channel: s16le mono PCM in batches of about 40 ms.
///
/// Listen with `{"device": <uid or null>, "sampleRate": <Hz>}`. Errors arrive
/// as `FlutterError(code: "failed")`.
///
/// - `audar/meeting-mic/pcm`: macOS voice processing (echo cancellation), so
///   a call playing through the speakers does not come back in as your voice.
/// - `audar/dictation-mic/pcm`, `audar/translate-mic/pcm`: the plain
///   microphone. One channel per use, because a channel has one listener and
///   a dictation can overlap a meeting or a translation.
///
/// Multi-channel inputs (the 3-microphone array of recent MacBook Pros)
/// are reduced to their first channel; a plain conversion to mono maps no
/// source channel and produces silence.
final class MicChannel: NSObject, FlutterStreamHandler {
  private let events: FlutterEventChannel
  private let voiceProcessing: Bool
  private let label: String
  private var sink: FlutterEventSink?
  private var mic: NativeMic?

  init(messenger: FlutterBinaryMessenger, name: String, voiceProcessing: Bool) {
    events = FlutterEventChannel(name: name, binaryMessenger: messenger)
    self.voiceProcessing = voiceProcessing
    label = name
    super.init()
    events.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    sink = eventSink
    let args = arguments as? [String: Any]
    let uid = args?["device"] as? String
    let rate = (args?["sampleRate"] as? NSNumber)?.doubleValue ?? 16_000
    let m = NativeMic(
      label: label,
      sampleRate: rate,
      voiceProcessing: voiceProcessing,
      onPCM: { [weak self] data in
        DispatchQueue.main.async { self?.sink?(FlutterStandardTypedData(bytes: data)) }
      },
      onError: { [weak self] message in
        DispatchQueue.main.async { self?.sink?(FlutterError(code: "failed", message: message, details: nil)) }
      })
    do {
      try m.start(deviceUID: uid)
    } catch {
      sink = nil
      return FlutterError(code: "failed", message: "\(error)", details: nil)
    }
    mic = m
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    mic?.stop()
    mic = nil
    sink = nil
    return nil
  }
}

private final class NativeMic {
  private let label: String
  private let voiceProcessing: Bool
  private let onPCM: (Data) -> Void
  private let onError: (String) -> Void
  private let engine = AVAudioEngine()
  private let queue = DispatchQueue(label: "audar.mic", qos: .userInitiated)
  private let outputFormat: AVAudioFormat
  private let batchBytes: Int
  private var converter: AVAudioConverter?
  private var pending = Data()
  private var configObserver: NSObjectProtocol?

  init(label: String, sampleRate: Double, voiceProcessing: Bool,
       onPCM: @escaping (Data) -> Void, onError: @escaping (String) -> Void) {
    self.label = label
    self.voiceProcessing = voiceProcessing
    self.onPCM = onPCM
    self.onError = onError
    outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true)!
    batchBytes = Int(sampleRate * 0.04) * 2 // 40 ms of s16le
  }

  func start(deviceUID: String?) throws {
    let input = engine.inputNode
    if let uid = deviceUID, let id = Self.deviceID(uid: uid), let unit = input.audioUnit {
      var dev = id
      let status = AudioUnitSetProperty(
        unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, UInt32(MemoryLayout<AudioDeviceID>.size))
      if status != noErr { NSLog("[Mic] %@: could not select %@ (%d); using the default input", label, uid, status) }
    }
    if voiceProcessing { enableVoiceProcessing(input) }
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, let conv = AVAudioConverter(from: format, to: outputFormat) else {
      throw NSError(domain: "Mic", code: 1, userInfo: [NSLocalizedDescriptionKey: "no usable input format"])
    }
    Self.useFirstChannel(conv, format)
    converter = conv
    input.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak self] buffer, _ in
      self?.queue.async { self?.receive(buffer) }
    }
    // The device can change under us (headphones in or out).
    configObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak self] _ in self?.restart() }
    engine.prepare()
    try engine.start()
    NSLog("[Mic] %@: capturing %.0f Hz x%d, voice processing %@", label, format.sampleRate, format.channelCount,
          input.isVoiceProcessingEnabled ? "on" : "off")
  }

  private func enableVoiceProcessing(_ input: AVAudioInputNode) {
    do {
      try input.setVoiceProcessingEnabled(true)
      if #available(macOS 14.0, *) {
        // Echo cancellation without turning other apps' audio down.
        input.voiceProcessingOtherAudioDuckingConfiguration =
          AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
      }
    } catch {
      NSLog("[Mic] %@: voice processing unavailable (%@); recording without echo cancellation", label, "\(error)")
    }
  }

  private func restart() {
    NSLog("[Mic] %@: audio configuration changed; restarting", label)
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, let conv = AVAudioConverter(from: format, to: outputFormat) else {
      onError("the microphone is no longer available")
      return
    }
    Self.useFirstChannel(conv, format)
    queue.sync { converter = conv }
    input.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak self] buffer, _ in
      self?.queue.async { self?.receive(buffer) }
    }
    do {
      try engine.start()
    } catch {
      onError("\(error)")
    }
  }

  func stop() {
    if let o = configObserver { NotificationCenter.default.removeObserver(o) }
    configObserver = nil
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    queue.sync {
      converter = nil
      pending.removeAll()
    }
  }

  private func receive(_ buffer: AVAudioPCMBuffer) {
    guard let converter, buffer.frameLength > 0 else { return }
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * outputFormat.sampleRate / buffer.format.sampleRate) + 32
    guard let out = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
    var given = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if given {
        status.pointee = .noDataNow
        return nil
      }
      given = true
      status.pointee = .haveData
      return buffer
    }
    guard error == nil, out.frameLength > 0, let samples = out.int16ChannelData else { return }
    pending.append(UnsafeBufferPointer(start: samples[0], count: Int(out.frameLength)))
    if pending.count >= batchBytes {
      onPCM(pending)
      pending = Data()
    }
  }

  /// Use the first channel of a multi-channel input. Voice processing puts
  /// the cleaned voice there; a raw microphone array has one usable mic per
  /// channel, and without a map the converter takes none of them (silence).
  private static func useFirstChannel(_ conv: AVAudioConverter, _ format: AVAudioFormat) {
    if format.channelCount > 1 { conv.channelMap = [0] }
  }

  private static func deviceID(uid: String) -> AudioDeviceID? {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return nil }
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return nil }
    for id in ids {
      var uidAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
      var value: Unmanaged<CFString>?
      var s = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
      if AudioObjectGetPropertyData(id, &uidAddress, 0, nil, &s, &value) == noErr, let v = value,
         (v.takeRetainedValue() as String) == uid {
        return id
      }
    }
    return nil
  }
}
