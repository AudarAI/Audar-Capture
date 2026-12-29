import AVFoundation
import CoreAudio
import FlutterMacOS

/// `audar/system-audio`: what the Mac plays (the other people on a call),
/// captured with a Core Audio process tap.
///
/// Listening on the `audar/system-audio/pcm` event channel starts the
/// capture and cancelling stops it. Events are s16le 16 kHz mono PCM,
/// about 40 ms each. Errors arrive as `FlutterError` with code
/// `unsupported` (before macOS 14.4) or `failed`.
///
/// The tap follows the default output device: switching to headphones
/// mid-call rebuilds it. Without the System Audio Recording permission
/// macOS delivers silence; the app checks the permission separately.
final class SystemAudioChannel: NSObject, FlutterStreamHandler {
  private let events: FlutterEventChannel
  private var sink: FlutterEventSink?
  private var capture: AnyObject?

  init(messenger: FlutterBinaryMessenger) {
    events = FlutterEventChannel(name: "audar/system-audio/pcm", binaryMessenger: messenger)
    super.init()
    events.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    guard #available(macOS 14.4, *) else {
      return FlutterError(code: "unsupported", message: "System audio capture needs macOS 14.4 or later", details: nil)
    }
    sink = eventSink
    let tap = SystemAudioTap(
      onPCM: { [weak self] data in
        DispatchQueue.main.async { self?.sink?(FlutterStandardTypedData(bytes: data)) }
      },
      onError: { [weak self] message in
        DispatchQueue.main.async { self?.sink?(FlutterError(code: "failed", message: message, details: nil)) }
      })
    do {
      try tap.start()
    } catch {
      sink = nil
      return FlutterError(code: "failed", message: "\(error)", details: nil)
    }
    capture = tap
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    if #available(macOS 14.4, *) { (capture as? SystemAudioTap)?.stop() }
    capture = nil
    sink = nil
    return nil
  }
}

struct SystemAudioError: Error, CustomStringConvertible {
  let description: String
  init(_ what: String, _ status: OSStatus) { description = "\(what) failed (\(status))" }
}

@available(macOS 14.4, *)
private final class SystemAudioTap {
  private let onPCM: (Data) -> Void
  private let onError: (String) -> Void
  /// Builds, rebuilds and tear-downs run here, in order.
  private let control = DispatchQueue(label: "audar.system-audio.control")
  /// The IO callback (conversion and batching) runs here. Objects it reads
  /// are only replaced after the device has stopped and this queue drained.
  private let io = DispatchQueue(label: "audar.system-audio.io", qos: .userInitiated)

  private var tapID = AudioObjectID(kAudioObjectUnknown)
  private var aggregateID = AudioObjectID(kAudioObjectUnknown)
  private var procID: AudioDeviceIOProcID?
  private var converter: AVAudioConverter?
  private var inputFormat: AVAudioFormat?
  private let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
  private var pending = Data()
  private var running = false
  private var outputListener: AudioObjectPropertyListenerBlock?

  /// 40 ms of 16 kHz s16le.
  private static let batchBytes = 1_280

  init(onPCM: @escaping (Data) -> Void, onError: @escaping (String) -> Void) {
    self.onPCM = onPCM
    self.onError = onError
  }

  func start() throws {
    try control.sync {
      running = true
      do {
        try build()
      } catch {
        running = false
        throw error
      }
    }
    // Rebuild on the new device when the user switches output (e.g. to AirPods).
    var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
    let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.outputChanged() }
    outputListener = listener
    AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, control, listener)
  }

  func stop() {
    if let listener = outputListener {
      var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
      AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, control, listener)
      outputListener = nil
    }
    control.sync {
      running = false
      tearDown()
    }
  }

  private func outputChanged() {
    guard running else { return }
    NSLog("[SystemAudio] default output changed; rebuilding the tap")
    tearDown()
    do {
      try build()
    } catch {
      running = false
      onError("\(error)")
    }
  }

  // MARK: Core Audio objects

  private func build() throws {
    let description = CATapDescription(stereoGlobalTapButExcludeProcesses: Self.ownProcessObject().map { [$0] } ?? [])
    description.uuid = UUID()
    description.name = "Audar Capture meeting audio"
    description.isPrivate = true
    description.muteBehavior = .unmuted
    var status = AudioHardwareCreateProcessTap(description, &tapID)
    guard status == noErr else { throw SystemAudioError("creating the process tap", status) }

    var asbd = AudioStreamBasicDescription()
    var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    var formatAddress = Self.address(kAudioTapPropertyFormat)
    status = AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &size, &asbd)
    guard status == noErr, let format = AVAudioFormat(streamDescription: &asbd) else {
      tearDown()
      throw SystemAudioError("reading the tap format", status)
    }
    inputFormat = format
    guard let conv = AVAudioConverter(from: format, to: outputFormat) else {
      tearDown()
      throw SystemAudioError("creating the converter", -1)
    }
    conv.downmix = true
    converter = conv

    guard let outputUID = Self.defaultOutputUID() else {
      tearDown()
      throw SystemAudioError("finding the output device", -1)
    }
    let aggregate: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Audar Capture System Audio",
      kAudioAggregateDeviceUIDKey: UUID().uuidString,
      kAudioAggregateDeviceMainSubDeviceKey: outputUID,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceIsStackedKey: false,
      kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
      kAudioAggregateDeviceTapListKey: [
        [kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: description.uuid.uuidString],
      ],
    ]
    status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
    guard status == noErr else {
      tearDown()
      throw SystemAudioError("creating the aggregate device", status)
    }
    status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, io) { [weak self] _, input, _, _, _ in
      self?.receive(input)
    }
    guard status == noErr else {
      tearDown()
      throw SystemAudioError("creating the IO proc", status)
    }
    status = AudioDeviceStart(aggregateID, procID)
    guard status == noErr else {
      tearDown()
      throw SystemAudioError("starting the device", status)
    }
    NSLog("[SystemAudio] capturing %.0f Hz x%d from output %@", format.sampleRate, format.channelCount, outputUID)
  }

  private func tearDown() {
    if aggregateID != kAudioObjectUnknown {
      if let proc = procID {
        AudioDeviceStop(aggregateID, proc)
        AudioDeviceDestroyIOProcID(aggregateID, proc)
      }
      AudioHardwareDestroyAggregateDevice(aggregateID)
    }
    if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
    procID = nil
    aggregateID = AudioObjectID(kAudioObjectUnknown)
    tapID = AudioObjectID(kAudioObjectUnknown)
    // No callback can be running or queued past this point.
    io.sync {
      converter = nil
      inputFormat = nil
      pending.removeAll(keepingCapacity: true)
      loggedFirst = false
      levelSamples = 0
      levelPeak = 0
      levelSum = 0
    }
  }

  // MARK: Audio

  /// What the first callback looked like, and the first of each failure:
  /// enough to diagnose a silent capture from the app log.
  private var loggedFirst = false, loggedUnreadable = false, loggedConversion = false

  private func receive(_ input: UnsafePointer<AudioBufferList>) {
    guard running, let format = inputFormat, let converter else { return }
    if !loggedFirst {
      loggedFirst = true
      let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
      NSLog("[SystemAudio] first buffer: %d buffer(s), %d bytes, %d channel(s) each, format %@",
            list.count, Int(list.first?.mDataByteSize ?? 0), Int(list.first?.mNumberChannels ?? 0), format.description)
    }
    // The aggregate device also carries the output device's own input
    // streams (voice processing elsewhere adds some): the tap is the last
    // buffer with the tap's channel count.
    let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
    guard let index = list.indices.last(where: { list[$0].mNumberChannels == format.channelCount }) else {
      if !loggedUnreadable {
        loggedUnreadable = true
        NSLog("[SystemAudio] no buffer with the tap's %d channels; skipping", format.channelCount)
      }
      return
    }
    var single = AudioBufferList(mNumberBuffers: 1, mBuffers: list[index])
    let frames = Int(list[index].mDataByteSize) / Int(format.streamDescription.pointee.mBytesPerFrame)
    guard frames > 0 else { return }
    let capacity = AVAudioFrameCount(Double(frames) * outputFormat.sampleRate / format.sampleRate) + 32
    guard let out = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
    var error: NSError?
    withUnsafePointer(to: &single) { ptr in
      guard let source = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: ptr, deallocator: nil),
            source.frameLength > 0 else { return }
      var given = false
      converter.convert(to: out, error: &error) { _, status in
        if given {
          status.pointee = .noDataNow
          return nil
        }
        given = true
        status.pointee = .haveData
        return source
      }
    }
    if let error {
      if !loggedConversion {
        loggedConversion = true
        NSLog("[SystemAudio] conversion failed: %@", error.localizedDescription)
      }
      return
    }
    guard out.frameLength > 0, let samples = out.int16ChannelData else { return }
    measure(samples[0], Int(out.frameLength))
    pending.append(UnsafeBufferPointer(start: samples[0], count: Int(out.frameLength)))
    if pending.count >= Self.batchBytes {
      onPCM(pending)
      pending = Data()
      pending.reserveCapacity(Self.batchBytes * 2)
    }
  }

  /// Logs the level of the first few seconds once: macOS hands over silence,
  /// not an error, when it is not letting the app record system audio.
  private var levelSamples = 0, levelPeak: Int32 = 0
  private var levelSum = 0.0
  private static let levelWindow = 48_000 // 3 s at 16 kHz

  private func measure(_ p: UnsafeMutablePointer<Int16>, _ n: Int) {
    guard levelSamples < Self.levelWindow else { return }
    for i in 0..<n {
      let v = Int32(p[i])
      levelPeak = max(levelPeak, abs(v))
      levelSum += Double(v) * Double(v)
    }
    levelSamples += n
    if levelSamples >= Self.levelWindow {
      let rms = (levelSum / Double(levelSamples)).squareRoot() / 32768
      NSLog("[SystemAudio] first 3 s: peak %d, %.1f dBFS%@", levelPeak, rms > 0 ? 20 * log10(rms) : -120,
            levelPeak == 0 ? " (silent: nothing playing, or System Audio Recording not allowed)" : "")
    }
  }

  // MARK: Helpers

  private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
  }

  private static func defaultOutputUID() -> String? {
    var device = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var address = address(kAudioHardwarePropertyDefaultOutputDevice)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
          device != kAudioObjectUnknown else { return nil }
    var uid: Unmanaged<CFString>?
    size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var uidAddress = Self.address(kAudioDevicePropertyDeviceUID)
    guard AudioObjectGetPropertyData(device, &uidAddress, 0, nil, &size, &uid) == noErr, let uid else { return nil }
    return uid.takeRetainedValue() as String
  }

  /// This app's own audio is left out of the tap.
  private static func ownProcessObject() -> AudioObjectID? {
    var pid = ProcessInfo.processInfo.processIdentifier
    var object = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var address = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
    return status == noErr && object != kAudioObjectUnknown ? object : nil
  }
}
