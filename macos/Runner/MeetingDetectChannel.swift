import Cocoa
import CoreAudio
import FlutterMacOS

/// `speakly/meetings/detect`: which other apps are recording from the
/// microphone (original `startMeetingAppMonitor` / `meeting-app:mic-status`),
/// the "Meeting Detected" popup (original `MeetingDetectWindow`) and the
/// end-of-meeting countdown card (original `MeetingEndReminderWindow`).
///
/// Dart → native: `start → {supported}`, `stop`,
/// `showPopup {appName, bundleId, title, startLabel, subtitle, closeLabel}`, `hidePopup`,
/// `showEndReminder {title, subtitle, stopLabel, keepLabel, snoozeTitle,
/// snoozeOptions: [{label, minutes}], seconds}` (also updates it), `hideEndReminder`,
/// `showMainWindow`.
/// Native → Dart: `micApps {apps: [{bundleId, name, pid}]}` whenever the set
/// changes, `popupStart`, `popupDismissed`, `endStop`, `endKeep`,
/// `endSnooze {minutes}`, `endHover {hovered}`.
///
/// Whitelisting, the 5 s sustain and per-session dedup live in Dart
/// (`MeetingDetector`); this side only reports facts and draws the card.
final class MeetingDetectChannel {
  private let channel: FlutterMethodChannel
  private let showMainWindow: () -> Void
  private var timer: Timer?
  private var lastReport: [[String: Any]] = []
  private lazy var popup = MeetingDetectPopup(
    onStart: { [weak self] in
      self?.showMainWindow()
      self?.channel.invokeMethod("popupStart", arguments: nil)
    },
    onDismiss: { [weak self] in self?.channel.invokeMethod("popupDismissed", arguments: nil) })
  private lazy var endReminder = MeetingEndPopup { [weak self] event, args in
    self?.channel.invokeMethod(event, arguments: args)
  }

  /// Polling interval: the Dart side needs 5 s of continuous use, so 1 s is plenty.
  static let pollInterval: TimeInterval = 1.0

  init(messenger: FlutterBinaryMessenger, showMainWindow: @escaping () -> Void) {
    self.showMainWindow = showMainWindow
    channel = FlutterMethodChannel(name: "speakly/meetings/detect", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "start":
      guard #available(macOS 14.2, *) else {
        result(["supported": false])
        return
      }
      startPolling()
      result(["supported": true])
    case "stop":
      timer?.invalidate()
      timer = nil
      lastReport = []
      result(nil)
    case "showPopup":
      popup.present(
        appName: args["appName"] as? String ?? "",
        bundleId: args["bundleId"] as? String ?? "",
        title: args["title"] as? String ?? "Meeting Detected",
        startLabel: args["startLabel"] as? String ?? "Start Recording",
        subtitle: args["subtitle"] as? String ?? "",
        closeLabel: args["closeLabel"] as? String ?? "Close")
      result(nil)
    case "hidePopup":
      popup.dismiss(notify: false)
      result(nil)
    case "showEndReminder":
      // The two cards share the top-right slot; the end reminder wins.
      popup.dismiss(notify: false)
      endReminder.present(
        title: args["title"] as? String ?? "",
        subtitle: args["subtitle"] as? String ?? "",
        stopLabel: args["stopLabel"] as? String ?? "Stop now",
        keepLabel: args["keepLabel"] as? String ?? "Keep recording",
        snoozeTitle: args["snoozeTitle"] as? String ?? "",
        snoozeOptions: (args["snoozeOptions"] as? [[String: Any]] ?? []).compactMap { o -> (String, Int)? in
          guard let label = o["label"] as? String, let minutes = (o["minutes"] as? NSNumber)?.intValue else { return nil }
          return (label, minutes)
        },
        seconds: (args["seconds"] as? NSNumber)?.intValue ?? 0)
      result(nil)
    case "hideEndReminder":
      endReminder.orderOut(nil)
      result(nil)
    case "showMainWindow":
      showMainWindow()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(macOS 14.2, *)
  private func startPolling() {
    guard timer == nil else { return }
    poll()
    timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in self?.poll() }
  }

  private func poll() {
    guard #available(macOS 14.2, *) else { return }
    let apps = MicProcesses.appsUsingInput().map { ["bundleId": $0.bundleId, "name": $0.name, "pid": Int($0.pid)] as [String: Any] }
    let key = { (list: [[String: Any]]) in list.map { "\($0["bundleId"] ?? "")#\($0["pid"] ?? 0)" }.sorted() }
    if key(apps) == key(lastReport) { return }
    lastReport = apps
    channel.invokeMethod("micApps", arguments: ["apps": apps])
  }
}

/// CoreAudio process objects (macOS 14.2+) that are capturing input, mapped to
/// the app responsible for them (Chrome Helper → Chrome, WebKit GPU → Safari).
enum MicProcesses {
  struct App { let bundleId: String; let name: String; let pid: pid_t }

  private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t
  private static let responsibleFor: ResponsibleFn? = {
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
    else { return nil }
    return unsafeBitCast(sym, to: ResponsibleFn.self)
  }()

  @available(macOS 14.2, *)
  static func appsUsingInput() -> [App] {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyProcessObjectList,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
    var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }

    let me = getpid()
    var byBundle: [String: App] = [:]
    for object in objects {
      guard isRunningInput(object), let pid = processPID(object), pid != me else { continue }
      // Resolve helpers to the app the user sees.
      var owner = pid
      if let responsible = responsibleFor?(pid), responsible > 0 { owner = responsible }
      if owner == me { continue }
      let running = NSRunningApplication(processIdentifier: owner) ?? NSRunningApplication(processIdentifier: pid)
      guard let bundleId = running?.bundleIdentifier ?? processBundleID(object), !bundleId.isEmpty,
        bundleId != Bundle.main.bundleIdentifier
      else { continue }
      if byBundle[bundleId] != nil { continue }
      let name = running?.localizedName ?? bundleId
      byBundle[bundleId] = App(bundleId: bundleId, name: name, pid: running?.processIdentifier ?? pid)
    }
    return byBundle.values.sorted { $0.bundleId.lowercased() < $1.bundleId.lowercased() }
  }

  @available(macOS 14.2, *)
  private static func isRunningInput(_ object: AudioObjectID) -> Bool {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioProcessPropertyIsRunningInput,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr && value != 0
  }

  @available(macOS 14.2, *)
  private static func processPID(_ object: AudioObjectID) -> pid_t? {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioProcessPropertyPID,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var pid: pid_t = 0
    var size = UInt32(MemoryLayout<pid_t>.size)
    guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &pid) == noErr, pid > 0 else { return nil }
    return pid
  }

  @available(macOS 14.2, *)
  private static func processBundleID(_ object: AudioObjectID) -> String? {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioProcessPropertyBundleID,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
    return value.takeRetainedValue() as String
  }
}

/// The original's 400×92 card in the top-right corner of the screen: app icon,
/// "Meeting Detected", the app name, a Start Recording button and a close
/// button. It floats on every Space without taking focus, closes itself after
/// 15 s (the countdown pauses while the pointer is over it) and shows the
/// countdown as a thin bar along the bottom.
final class MeetingDetectPopup: NSPanel {
  static let size = NSSize(width: 400, height: 92)
  static let autoClose: TimeInterval = 15
  static let tick: TimeInterval = 0.25
  /// Gap to the right edge of the work area (the original card sits 40 px in,
  /// the panel's 6 pt shadow inset makes up the rest).
  static let rightGap: CGFloat = 34

  private var onStart: () -> Void = {}
  private var onDismiss: () -> Void = {}
  private let card = NSView()
  private let icon = NSImageView()
  private let titleLabel = NSTextField(labelWithString: "")
  private let appLabel = NSTextField(labelWithString: "")
  private let startButton = ClickThroughButton()
  private let subtitleLabel = NSTextField(labelWithString: "")
  private let closeButton = ClickThroughButton()
  private let progress = NSView()
  private var countdown: Timer?
  private var remaining: TimeInterval = 0
  private var hovering = false
  private var tracking: NSTrackingArea?

  convenience init(onStart: @escaping () -> Void, onDismiss: @escaping () -> Void) {
    self.init(
      contentRect: NSRect(origin: .zero, size: MeetingDetectPopup.size),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    self.onStart = onStart
    self.onDismiss = onDismiss
    isFloatingPanel = true
    level = .screenSaver
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    becomesKeyOnlyIfNeeded = true
    build()
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  private func build() {
    let root = NSView(frame: NSRect(origin: .zero, size: Self.size))
    contentView = root
    card.frame = root.bounds.insetBy(dx: 6, dy: 6)
    card.autoresizingMask = [.width, .height]
    card.wantsLayer = true
    card.layer?.cornerRadius = 14
    card.layer?.masksToBounds = true
    card.layer?.borderWidth = 1
    root.addSubview(card)

    icon.imageScaling = .scaleProportionallyUpOrDown
    titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
    appLabel.font = .systemFont(ofSize: 12)
    appLabel.lineBreakMode = .byTruncatingTail
    subtitleLabel.font = .systemFont(ofSize: 10)
    subtitleLabel.alignment = .center

    startButton.bezelStyle = .rounded
    startButton.controlSize = .regular
    startButton.keyEquivalent = ""
    startButton.target = self
    startButton.action = #selector(startClicked)

    closeButton.isBordered = false
    closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)
    closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
    closeButton.target = self
    closeButton.action = #selector(closeClicked)

    progress.wantsLayer = true
    for v in [icon, titleLabel, appLabel, startButton, subtitleLabel, closeButton, progress] as [NSView] {
      card.addSubview(v)
    }
    layoutCard()
  }

  private func layoutCard() {
    let w = card.bounds.width, h = card.bounds.height
    icon.frame = NSRect(x: 14, y: (h - 32) / 2, width: 32, height: 32)
    closeButton.frame = NSRect(x: w - 24, y: h - 22, width: 16, height: 16)
    let buttonWidth: CGFloat = 128
    startButton.frame = NSRect(x: w - buttonWidth - 30, y: h / 2 - 6, width: buttonWidth, height: 28)
    subtitleLabel.frame = NSRect(x: w - buttonWidth - 30, y: h / 2 - 22, width: buttonWidth, height: 14)
    let textX: CGFloat = 56, textW = w - buttonWidth - 30 - textX - 8
    titleLabel.frame = NSRect(x: textX, y: h / 2 + 1, width: textW, height: 18)
    appLabel.frame = NSRect(x: textX, y: h / 2 - 18, width: textW, height: 16)
    progress.frame = NSRect(x: 0, y: 0, width: 0, height: 2)
  }

  private func applyColors() {
    let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    card.layer?.backgroundColor = (dark ? NSColor(white: 0.14, alpha: 0.98) : NSColor(white: 1, alpha: 0.98)).cgColor
    card.layer?.borderColor = (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.08)).cgColor
    titleLabel.textColor = dark ? .white : NSColor(white: 0.1, alpha: 1)
    appLabel.textColor = dark ? NSColor(white: 1, alpha: 0.6) : NSColor(white: 0.42, alpha: 1)
    subtitleLabel.textColor = appLabel.textColor
    closeButton.contentTintColor = appLabel.textColor
    progress.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.7).cgColor
  }

  func present(appName: String, bundleId: String, title: String, startLabel: String, subtitle: String, closeLabel: String) {
    titleLabel.stringValue = title
    appLabel.stringValue = appName
    startButton.title = startLabel
    subtitleLabel.stringValue = subtitle
    closeButton.toolTip = closeLabel
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
      icon.image = NSWorkspace.shared.icon(forFile: url.path)
    } else {
      icon.image = NSApp.applicationIconImage
    }
    applyColors()
    position()
    installTracking()
    orderFrontRegardless()
    startCountdown()
  }

  /// Top-right of the screen under the pointer, just below the menu bar.
  private func position() {
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    let origin = NSPoint(x: area.maxX - Self.size.width - Self.rightGap, y: area.maxY - Self.size.height)
    setFrame(NSRect(origin: origin, size: Self.size), display: true)
  }

  private func installTracking() {
    if let tracking { contentView?.removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: contentView?.bounds ?? .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    contentView?.addTrackingArea(area)
    tracking = area
  }

  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }

  private func startCountdown() {
    countdown?.invalidate()
    remaining = Self.autoClose
    hovering = false
    updateProgress()
    countdown = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [weak self] _ in
      guard let self else { return }
      if self.hovering { return }
      self.remaining -= Self.tick
      self.updateProgress()
      if self.remaining <= 0 { self.dismiss(notify: true) }
    }
  }

  private func updateProgress() {
    let done = 1 - max(0, remaining) / Self.autoClose
    progress.frame.size.width = card.bounds.width * CGFloat(done)
  }

  @objc private func startClicked() {
    dismiss(notify: false)
    onStart()
  }

  @objc private func closeClicked() {
    dismiss(notify: true)
  }

  func dismiss(notify: Bool) {
    countdown?.invalidate()
    countdown = nil
    guard isVisible else { return }
    orderOut(nil)
    if notify { onDismiss() }
  }
}

/// A non-activating panel never becomes key, so its buttons must take the
/// first click themselves (same as the permission drag helper).
private final class ClickThroughButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The original's end-countdown card ("hard-stop" variant) in the same
/// top-right slot: title with the seconds left in red, subtitle, Stop now,
/// Keep recording and a caret menu to mute reminders for a while. Dart owns
/// the countdown and re-sends `seconds`; hovering reports `endHover` so the
/// countdown can wait, as in the original.
final class MeetingEndPopup: NSPanel {
  static let size = NSSize(width: 400, height: 132)

  private var send: (String, Any?) -> Void = { _, _ in }
  private let card = NSView()
  private let titleLabel = NSTextField(labelWithString: "")
  private let secondsLabel = NSTextField(labelWithString: "")
  private let subtitleLabel = NSTextField(wrappingLabelWithString: "")
  private let stopButton = ClickThroughButton()
  private let keepButton = ClickThroughButton()
  private let snoozeButton = ClickThroughButton()
  private var snoozeTitle = ""
  private var snoozeOptions: [(String, Int)] = []
  private var tracking: NSTrackingArea?
  private var hovering = false

  convenience init(send: @escaping (String, Any?) -> Void) {
    self.init(
      contentRect: NSRect(origin: .zero, size: MeetingEndPopup.size),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    self.send = send
    isFloatingPanel = true
    level = .screenSaver
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    build()
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  private func build() {
    let root = NSView(frame: NSRect(origin: .zero, size: Self.size))
    contentView = root
    card.frame = root.bounds.insetBy(dx: 6, dy: 6)
    card.wantsLayer = true
    card.layer?.cornerRadius = 14
    card.layer?.masksToBounds = true
    card.layer?.borderWidth = 1
    root.addSubview(card)

    titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
    titleLabel.lineBreakMode = .byTruncatingTail
    secondsLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    secondsLabel.textColor = .systemRed
    secondsLabel.alignment = .right
    subtitleLabel.font = .systemFont(ofSize: 12)
    subtitleLabel.maximumNumberOfLines = 2

    stopButton.bezelStyle = .rounded
    stopButton.target = self
    stopButton.action = #selector(stopClicked)
    keepButton.bezelStyle = .rounded
    keepButton.keyEquivalent = ""
    keepButton.target = self
    keepButton.action = #selector(keepClicked)
    snoozeButton.bezelStyle = .rounded
    snoozeButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
    snoozeButton.imagePosition = .imageOnly
    snoozeButton.target = self
    snoozeButton.action = #selector(snoozeClicked)

    for v in [titleLabel, secondsLabel, subtitleLabel, stopButton, keepButton, snoozeButton] as [NSView] {
      card.addSubview(v)
    }
    let w = card.bounds.width, h = card.bounds.height
    titleLabel.frame = NSRect(x: 16, y: h - 34, width: w - 32 - 60, height: 20)
    secondsLabel.frame = NSRect(x: w - 16 - 60, y: h - 34, width: 60, height: 20)
    subtitleLabel.frame = NSRect(x: 16, y: h - 70, width: w - 32, height: 32)
    snoozeButton.frame = NSRect(x: w - 16 - 30, y: 12, width: 30, height: 28)
    keepButton.frame = NSRect(x: w - 16 - 30 - 4 - 130, y: 12, width: 130, height: 28)
    stopButton.frame = NSRect(x: w - 16 - 30 - 4 - 130 - 8 - 100, y: 12, width: 100, height: 28)
  }

  private func applyColors() {
    let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    card.layer?.backgroundColor = (dark ? NSColor(white: 0.14, alpha: 0.98) : NSColor(white: 1, alpha: 0.98)).cgColor
    card.layer?.borderColor = (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.08)).cgColor
    titleLabel.textColor = dark ? .white : NSColor(white: 0.1, alpha: 1)
    subtitleLabel.textColor = dark ? NSColor(white: 1, alpha: 0.6) : NSColor(white: 0.42, alpha: 1)
  }

  func present(
    title: String, subtitle: String, stopLabel: String, keepLabel: String,
    snoozeTitle: String, snoozeOptions: [(String, Int)], seconds: Int
  ) {
    titleLabel.stringValue = title
    subtitleLabel.stringValue = subtitle
    stopButton.title = stopLabel
    keepButton.title = keepLabel
    snoozeButton.toolTip = snoozeTitle
    snoozeButton.isHidden = snoozeOptions.isEmpty
    self.snoozeTitle = snoozeTitle
    self.snoozeOptions = snoozeOptions
    secondsLabel.stringValue = String(format: "%d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
    guard !isVisible else { return }
    applyColors()
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    if let area = screen?.visibleFrame {
      setFrameOrigin(NSPoint(x: area.maxX - Self.size.width - MeetingDetectPopup.rightGap, y: area.maxY - Self.size.height))
    }
    if let tracking { contentView?.removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: contentView?.bounds ?? .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    contentView?.addTrackingArea(area)
    tracking = area
    hovering = false
    orderFrontRegardless()
  }

  override func mouseEntered(with event: NSEvent) { setHover(true) }
  override func mouseExited(with event: NSEvent) { setHover(false) }

  override func orderOut(_ sender: Any?) {
    if hovering { setHover(false) }
    super.orderOut(sender)
  }

  private func setHover(_ on: Bool) {
    guard on != hovering else { return }
    hovering = on
    send("endHover", ["hovered": on])
  }

  @objc private func stopClicked() {
    orderOut(nil)
    send("endStop", nil)
  }

  @objc private func keepClicked() {
    orderOut(nil)
    send("endKeep", nil)
  }

  @objc private func snoozeClicked() {
    let menu = NSMenu()
    let header = NSMenuItem(title: snoozeTitle, action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    menu.addItem(.separator())
    for (label, minutes) in snoozeOptions {
      let item = NSMenuItem(title: label, action: #selector(snoozeChosen(_:)), keyEquivalent: "")
      item.target = self
      item.tag = minutes
      menu.addItem(item)
    }
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: snoozeButton.bounds.height + 4), in: snoozeButton)
  }

  @objc private func snoozeChosen(_ item: NSMenuItem) {
    orderOut(nil)
    send("endSnooze", ["minutes": item.tag])
  }
}
