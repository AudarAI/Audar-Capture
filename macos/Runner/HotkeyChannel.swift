import ApplicationServices
import Cocoa
import FlutterMacOS

/// `speakly/hotkeys`: the global hotkey tap for lib/platform/global_hotkeys.dart
/// (original NativeHelper `startKeyMonitoring` / `updateHotkeys` /
/// `setFnKeySuppression`, see docs/ANALYSIS.md "Hotkey tap").
///
/// Triggers are sent back as `hotkeyTriggered {hotkeyId, eventType, timestamp}`
/// with `eventType` `pressed` | `released` and epoch-ms timestamps.
final class HotkeyChannel {
  private let channel: FlutterMethodChannel
  private let monitor = KeyMonitor()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/hotkeys", binaryMessenger: messenger)
    monitor.onTrigger = { [weak self] id, edge, timestamp in
      DispatchQueue.main.async {
        self?.channel.invokeMethod(
          "hotkeyTriggered", arguments: ["hotkeyId": id, "eventType": edge, "timestamp": timestamp])
      }
    }
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "startKeyMonitoring":
      // An active (swallowing) session tap needs Accessibility.
      guard AXIsProcessTrusted() else {
        result(["success": false, "error": "accessibility"])
        return
      }
      result(monitor.start() ? ["success": true] : ["success": false, "error": "tapCreate"])
    case "stopKeyMonitoring":
      monitor.stop()
      result(["success": true])
    case "updateHotkeys":
      var hotkeys: [String: Set<Int>] = [:]
      for entry in args["hotkeys"] as? [[String: Any]] ?? [] {
        guard let id = entry["id"] as? String else { continue }
        let keys = (entry["keyCodes"] as? [NSNumber] ?? []).map { $0.intValue }
        let buttons = (entry["mouseButtons"] as? [NSNumber] ?? []).map { 0x10000 + $0.intValue }
        let codes = Set(keys + buttons)
        if !codes.isEmpty { hotkeys[id] = codes }
      }
      monitor.update(hotkeys)
      result(["success": true, "count": hotkeys.count])
    case "setFnKeySuppression":
      monitor.setFnSuppression(args["suppress"] as? Bool ?? false)
      result(["success": true])
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Exact-set chord matching on a session event tap running on its own thread
/// (mirrors lib/core/hotkeys/chord_matcher.dart).
final class KeyMonitor {
  static let fnKey = 63
  static let globeKey = 179

  /// Device-dependent modifier flag bits (IOKit `NX_DEVICE*KEYMASK`) by
  /// keycode, so left and right modifiers stay distinct.
  private static let modifierMasks: [Int: UInt64] = [
    0x3B: 0x0000_0001,  // left control
    0x38: 0x0000_0002,  // left shift
    0x3C: 0x0000_0004,  // right shift
    0x37: 0x0000_0008,  // left command
    0x36: 0x0000_0010,  // right command
    0x3A: 0x0000_0020,  // left option
    0x3D: 0x0000_0040,  // right option
    0x3E: 0x0000_2000,  // right control
    0x3F: CGEventFlags.maskSecondaryFn.rawValue,  // fn
  ]

  var onTrigger: ((String, String, Int) -> Void)?

  private let lock = NSLock()
  private var hotkeys: [String: Set<Int>] = [:]
  private var byCodes: [Set<Int>: String] = [:]
  private var pressed: Set<Int> = []
  private var triggered: Set<String> = []
  private var suppressFn = false

  private var tap: CFMachPort?
  private var runLoop: CFRunLoop?
  private var thread: Thread?
  /// Keeps App Nap from delaying hotkeys while the window is hidden in the tray.
  private var activity: NSObjectProtocol?

  /// Idempotent. False when the tap cannot be created (not trusted).
  func start() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if tap != nil { return true }
    let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .otherMouseDown, .otherMouseUp]
    let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    guard
      let port = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: mask,
        callback: { _, type, event, info in
          let monitor = Unmanaged<KeyMonitor>.fromOpaque(info!).takeUnretainedValue()
          return monitor.handle(type, event)
        },
        userInfo: Unmanaged.passUnretained(self).toOpaque())
    else {
      NSLog("[Hotkeys] CGEventTapCreate failed")
      return false
    }
    tap = port
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
    let thread = Thread { [weak self] in
      let loop = CFRunLoopGetCurrent()
      self?.lock.lock()
      self?.runLoop = loop
      self?.lock.unlock()
      CFRunLoopAddSource(loop, source, .commonModes)
      CGEvent.tapEnable(tap: port, enable: true)
      CFRunLoopRun()
    }
    thread.name = "speakly.hotkeys"
    thread.start()
    self.thread = thread
    activity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep, reason: "Listening for the dictation hotkey")
    NSLog("[Hotkeys] key monitoring started")
    return true
  }

  func stop() {
    lock.lock()
    defer { lock.unlock() }
    guard let port = tap else { return }
    CGEvent.tapEnable(tap: port, enable: false)
    CFMachPortInvalidate(port)
    if let loop = runLoop { CFRunLoopStop(loop) }
    tap = nil
    runLoop = nil
    thread = nil
    if let activity { ProcessInfo.processInfo.endActivity(activity) }
    activity = nil
    pressed.removeAll()
    triggered.removeAll()
  }

  /// Replaces the registrations, clears pressed/triggered state and turns Fn
  /// suppression on whenever a chord contains Fn (as the original does).
  func update(_ next: [String: Set<Int>]) {
    lock.lock()
    defer { lock.unlock() }
    hotkeys = next
    byCodes = [:]
    for (id, codes) in next where byCodes[codes] == nil { byCodes[codes] = id }
    pressed.removeAll()
    triggered.removeAll()
    suppressFn = next.values.contains { $0.contains(KeyMonitor.fnKey) }
  }

  func setFnSuppression(_ on: Bool) {
    lock.lock()
    suppressFn = on
    lock.unlock()
  }

  private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      lock.lock()
      pressed.removeAll()
      let port = tap
      lock.unlock()
      NSLog("[Hotkeys] tap disabled (%d), re-enabling", type.rawValue)
      if let port { CGEvent.tapEnable(tap: port, enable: true) }
      return Unmanaged.passUnretained(event)
    }
    // Our own Cmd+V (TextInsertion.swift) must never trigger or be swallowed.
    if SimulatedInput.isOwn(event) { return Unmanaged.passUnretained(event) }

    lock.lock()
    let flags = event.flags.rawValue
    let code: Int
    let isPress: Bool
    switch type {
    case .keyDown, .keyUp:
      code = Int(event.getIntegerValueField(.keyboardEventKeycode))
      isPress = type == .keyDown
    case .flagsChanged:
      code = Int(event.getIntegerValueField(.keyboardEventKeycode))
      guard let mask = KeyMonitor.modifierMasks[code] else {
        lock.unlock()
        return Unmanaged.passUnretained(event)
      }
      isPress = flags & mask != 0
    case .otherMouseDown, .otherMouseUp:
      code = 0x10000 + Int(event.getIntegerValueField(.mouseEventButtonNumber))
      // Mouse buttons only matter when some chord uses them.
      guard hotkeys.values.contains(where: { $0.contains(code) }) else {
        lock.unlock()
        return Unmanaged.passUnretained(event)
      }
      isPress = type == .otherMouseDown
    default:
      lock.unlock()
      return Unmanaged.passUnretained(event)
    }

    if isPress { pressed.insert(code) } else { pressed.remove(code) }
    // Modifiers whose flag is clear are not held, whatever we saw before.
    for (key, mask) in KeyMonitor.modifierMasks where flags & mask == 0 && key != code {
      pressed.remove(key)
    }

    let now = Int(Date().timeIntervalSince1970 * 1000)
    var events: [(String, String)] = []
    var swallow = false
    if isPress {
      if let id = byCodes[pressed], !triggered.contains(id) {
        triggered.insert(id)
        events.append((id, "pressed"))
        swallow = true
      }
    } else {
      for id in triggered where !(hotkeys[id] ?? []).isSubset(of: pressed) {
        triggered.remove(id)
        events.append((id, "released"))
      }
    }
    // Keys of an active chord (including auto-repeat) never reach the app.
    if triggered.contains(where: { hotkeys[$0]?.contains(code) ?? false }) { swallow = true }
    // Keeps the system emoji / dictation action from firing on Fn or globe.
    if suppressFn && (code == KeyMonitor.fnKey || code == KeyMonitor.globeKey) { swallow = true }
    lock.unlock()

    for (id, edge) in events { onTrigger?(id, edge, now) }
    return swallow ? nil : Unmanaged.passUnretained(event)
  }
}
