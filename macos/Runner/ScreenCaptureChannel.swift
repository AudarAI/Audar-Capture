import AVFoundation
import Cocoa
import FlutterMacOS
import ScreenCaptureKit

/// `speakly/capture`: the clipboard manager's screenshot, scroll capture and
/// screen recording (original `ScreenshotOverlay`, `CaptureEngineWindow` and
/// the helper's `captureScreenshot`) — `NativeScreenCapture` in
/// lib/platform/screen_capture_native.dart.
///
/// - `screenshot → {status}`: the system's interactive capture
///   (`screencapture -i`: drag a region, Space for a window, Esc cancels);
///   the PNG goes on the clipboard.
/// - `scrollCapture {texts} → {status}`: drag a region, then scroll it; the
///   frames are stitched into one tall PNG on the clipboard. Called again
///   while it runs, it finishes (the bar's Done does the same).
/// - `recording {texts} → {status, path?}`: drag a region (a click takes the
///   whole screen) and record it to ~/Movies/Speakly as H.264 .mov; the file
///   goes on the clipboard. Called again while it runs, it stops.
///
/// `status` is `done`, `cancelled`, `finishing` (the call that stopped a
/// running capture; the first call then returns), `busy`, `permission`
/// (Screen Recording not granted — the system prompt or System Settings is
/// shown), `unsupported` (scroll capture and recording need macOS 12.3) or
/// `failed`. `texts`: `selectHint`, `hint`, `done`, `cancel`, `stop`.
///
/// Clipboard writes are ordinary ones: the clipboard monitor records them
/// like any copy.
final class ScreenCaptureChannel {
  private let channel: FlutterMethodChannel
  private let selector = RegionSelector()
  private var selecting = false
  private var shooting: Process?
  private var session: AnyObject?
  private var sessionKind: String?
  private var finishSession: (() -> Void)?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/capture", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private var idle: Bool { !selecting && shooting == nil && sessionKind == nil }

  private static func reply(_ status: String, _ path: String? = nil) -> [String: Any] {
    var out: [String: Any] = ["status": status]
    if let path { out["path"] = path }
    return out
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let texts = args["texts"] as? [String: String] ?? [:]
    switch call.method {
    case "screenshot":
      screenshot(result)
    case "scrollCapture", "recording":
      toggle(call.method, texts, result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: screenshot

  private func screenshot(_ result: @escaping FlutterResult) {
    guard idle else { return result(Self.reply("busy")) }
    guard Self.ensurePermission() else { return result(Self.reply("permission")) }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("speakly-shot-\(UUID().uuidString).png")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    // -i: interactive (region, Space toggles window mode, Esc cancels); -x: silent.
    process.arguments = ["-i", "-x", url.path]
    process.terminationHandler = { [weak self] _ in
      DispatchQueue.main.async {
        self?.shooting = nil
        defer { try? FileManager.default.removeItem(at: url) }
        guard let png = try? Data(contentsOf: url), !png.isEmpty else {
          return result(Self.reply("cancelled"))
        }
        result(Self.reply(Self.writeImage(png) ? "done" : "failed"))
      }
    }
    do {
      try process.run()
      shooting = process
    } catch {
      NSLog("[ScreenCapture] screencapture failed to start: %@", "\(error)")
      result(Self.reply("failed"))
    }
  }

  // MARK: scroll capture / recording

  private func toggle(_ kind: String, _ texts: [String: String], _ result: @escaping FlutterResult) {
    if sessionKind == kind, let finish = finishSession {
      finish()
      return result(Self.reply("finishing"))
    }
    guard idle else { return result(Self.reply("busy")) }
    guard #available(macOS 12.3, *) else { return result(Self.reply("unsupported")) }
    guard Self.ensurePermission() else { return result(Self.reply("permission")) }
    selecting = true
    selector.begin(hint: texts["selectHint"] ?? "", allowClick: kind == "recording") { [weak self] rect, screen in
      guard let self else { return }
      self.selecting = false
      guard let rect, let screen else { return result(Self.reply("cancelled")) }
      self.startSession(kind, rect: rect, screen: screen, texts: texts, result: result)
    }
  }

  @available(macOS 12.3, *)
  private func startSession(
    _ kind: String, rect: NSRect, screen: NSScreen, texts: [String: String], result: @escaping FlutterResult
  ) {
    let done: (String, String?) -> Void = { [weak self] status, path in
      self?.session = nil
      self?.sessionKind = nil
      self?.finishSession = nil
      result(Self.reply(status, path))
    }
    sessionKind = kind
    if kind == "recording" {
      let s = RecordingSession(rect: rect, screen: screen, texts: texts, completion: done)
      session = s
      finishSession = { [weak s] in s?.finish() }
      // The selection overlay is gone from the screen before frames start.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { s.start() }
    } else {
      let s = ScrollCaptureSession(channel: channel, rect: rect, screen: screen, texts: texts, completion: done)
      session = s
      finishSession = { [weak s] in s?.finish() }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { s.start() }
    }
  }

  // MARK: helpers

  /// Screen Recording access. The first time it asks (the system prompt);
  /// after that it opens the Privacy pane, since macOS only prompts once.
  static func ensurePermission() -> Bool {
    if CGPreflightScreenCaptureAccess() { return true }
    let key = "speakly.screenCaptureRequested"
    if UserDefaults.standard.bool(forKey: key) {
      if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
        NSWorkspace.shared.open(url)
      }
    } else {
      UserDefaults.standard.set(true, forKey: key)
      _ = CGRequestScreenCaptureAccess()
    }
    NSLog("[ScreenCapture] Screen Recording not granted")
    return false
  }

  static func writeImage(_ png: Data) -> Bool {
    let board = NSPasteboard.general
    board.clearContents()
    return board.setData(png, forType: .png)
  }

  static func writeFile(_ url: URL) -> Bool {
    let board = NSPasteboard.general
    board.clearContents()
    return board.writeObjects([url as NSURL])
  }
}

private extension NSScreen {
  var displayID: CGDirectDisplayID? {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
  }
}

// MARK: - Region selection

/// Borderless, never activates Speakly; [keyable] ones take the keyboard.
private final class OverlayPanel: NSPanel {
  var keyable = false

  convenience init(frame: NSRect, level: NSWindow.Level) {
    self.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    self.level = level
    isFloatingPanel = true
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
  }

  override var canBecomeKey: Bool { keyable }
  override var canBecomeMain: Bool { false }
}

/// A dimmed screen with a hint; dragging cuts out the selection. Esc or a
/// right click cancels; Return takes the selection (or the whole screen
/// when [allowClick]).
private final class SelectionView: NSView {
  var hint = ""
  var allowClick = false
  var onDone: (NSRect) -> Void = { _ in }
  var onCancel: () -> Void = {}
  private var anchor: NSPoint?
  private var selection: NSRect?

  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(
      rect: bounds, options: [.mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
  }

  override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
  override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

  override func draw(_ dirtyRect: NSRect) {
    let dim = NSBezierPath(rect: bounds)
    if let r = selection {
      dim.appendRect(r)
      dim.windingRule = .evenOdd
    }
    NSColor.black.withAlphaComponent(0.35).setFill()
    dim.fill()

    if let r = selection {
      NSColor.white.setStroke()
      let edge = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
      edge.lineWidth = 1
      edge.stroke()
      let size = NSAttributedString(string: "\(Int(r.width)) × \(Int(r.height))", attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
      ])
      let y = r.maxY + 4 + size.size().height < bounds.maxY ? r.maxY + 4 : r.maxY - size.size().height - 4
      size.draw(at: NSPoint(x: r.minX + 2, y: y))
    }

    if !hint.isEmpty {
      let text = NSAttributedString(string: hint, attributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium),
        .foregroundColor: NSColor.white,
      ])
      let s = text.size()
      let box = NSRect(x: bounds.midX - s.width / 2 - 14, y: bounds.maxY - 90, width: s.width + 28, height: s.height + 14)
      NSColor.black.withAlphaComponent(0.65).setFill()
      NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
      text.draw(at: NSPoint(x: box.minX + 14, y: box.minY + 7))
    }
  }

  private func clamped(_ event: NSEvent) -> NSPoint {
    let p = convert(event.locationInWindow, from: nil)
    return NSPoint(x: min(max(p.x, bounds.minX), bounds.maxX), y: min(max(p.y, bounds.minY), bounds.maxY))
  }

  override func mouseDown(with event: NSEvent) {
    anchor = clamped(event)
    selection = nil
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let a = anchor else { return }
    let p = clamped(event)
    selection = NSRect(x: min(a.x, p.x), y: min(a.y, p.y), width: abs(p.x - a.x), height: abs(p.y - a.y))
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    guard anchor != nil else { return }
    anchor = nil
    if let r = selection?.integral, r.width >= 16, r.height >= 16 {
      return onDone(r)
    }
    selection = nil
    needsDisplay = true
    if allowClick { onDone(bounds) }
  }

  override func rightMouseDown(with event: NSEvent) { onCancel() }

  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 53:  // Esc
      onCancel()
    case 36, 76:  // Return, Enter
      if let r = selection?.integral, r.width >= 16, r.height >= 16 {
        onDone(r)
      } else if allowClick {
        onDone(bounds)
      }
    default:
      super.keyDown(with: event)
    }
  }
}

/// One selection overlay per screen; reports the selection in global
/// (Cocoa) coordinates with its screen, or nil when cancelled.
private final class RegionSelector {
  private var panels: [OverlayPanel] = []
  private var completion: ((NSRect?, NSScreen?) -> Void)?

  func begin(hint: String, allowClick: Bool, completion: @escaping (NSRect?, NSScreen?) -> Void) {
    self.completion = completion
    let mouse = NSEvent.mouseLocation
    for screen in NSScreen.screens {
      let panel = OverlayPanel(frame: screen.frame, level: .screenSaver)
      panel.keyable = true
      let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
      view.hint = hint
      view.allowClick = allowClick
      view.onDone = { [weak self] r in
        self?.end(r.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY), screen)
      }
      view.onCancel = { [weak self] in self?.end(nil, nil) }
      panel.contentView = view
      if NSMouseInRect(mouse, screen.frame, false) {
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
      } else {
        panel.orderFrontRegardless()
      }
      panels.append(panel)
    }
    NSCursor.crosshair.push()
  }

  private func end(_ rect: NSRect?, _ screen: NSScreen?) {
    guard let completion else { return }
    self.completion = nil
    NSCursor.pop()
    panels.forEach { $0.orderOut(nil) }
    panels.removeAll()
    completion(rect, screen)
  }
}

// MARK: - Capture chrome

private final class ClosureButton: NSButton {
  var onClick: () -> Void = {}

  convenience init(title: String, onClick: @escaping () -> Void) {
    self.init(frame: .zero)
    self.title = title
    self.onClick = onClick
    bezelStyle = .rounded
    target = self
    action = #selector(clicked)
    sizeToFit()
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  @objc private func clicked() { onClick() }
}

private final class BorderView: NSView {
  var color: NSColor = .systemRed

  override func draw(_ dirtyRect: NSRect) {
    color.setStroke()
    let path = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
    path.lineWidth = 3
    path.stroke()
  }
}

/// A frame just outside the captured area (click-through) and a small bar
/// with a status line and buttons, below it when there is room. Both are
/// left out of the capture.
private final class CaptureChrome {
  static let barHeight: CGFloat = 40

  private let border: OverlayPanel
  private let bar: OverlayPanel
  private let label: NSTextField

  init(rect: NSRect, screen: NSScreen, color: NSColor, status: String, buttons: [(String, () -> Void)]) {
    let border = OverlayPanel(frame: rect.insetBy(dx: -3, dy: -3), level: .statusBar)
    border.ignoresMouseEvents = true
    let edge = BorderView(frame: NSRect(origin: .zero, size: border.frame.size))
    edge.color = color
    border.contentView = edge

    let label = NSTextField(labelWithString: status)
    label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    label.lineBreakMode = .byTruncatingTail
    label.sizeToFit()
    let made = buttons.map { ClosureButton(title: $0.0, onClick: $0.1) }
    let pad: CGFloat = 12, gap: CGFloat = 8
    let labelWidth = min(max(label.frame.width, 90), 420)
    let width = pad + labelWidth + made.reduce(CGFloat(0)) { $0 + gap + $1.frame.width } + pad
    let bar = OverlayPanel(frame: NSRect(x: 0, y: 0, width: width, height: CaptureChrome.barHeight), level: .statusBar)
    bar.hasShadow = true
    let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: CaptureChrome.barHeight))
    effect.material = .hudWindow
    effect.blendingMode = .behindWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.cornerRadius = 10
    effect.layer?.masksToBounds = true
    bar.contentView = effect
    label.frame = NSRect(
      x: pad, y: (CaptureChrome.barHeight - label.frame.height) / 2, width: labelWidth, height: label.frame.height)
    effect.addSubview(label)
    var x = pad + labelWidth
    for b in made {
      x += gap
      b.setFrameOrigin(NSPoint(x: x, y: (CaptureChrome.barHeight - b.frame.height) / 2))
      effect.addSubview(b)
      x += b.frame.width
    }
    bar.setFrameOrigin(CaptureChrome.barOrigin(rect: rect, size: bar.frame.size, area: screen.visibleFrame))

    self.border = border
    self.bar = bar
    self.label = label
    border.orderFrontRegardless()
    bar.orderFrontRegardless()
  }

  var windowIDs: [CGWindowID] {
    [border, bar].compactMap { $0.windowNumber > 0 ? CGWindowID($0.windowNumber) : nil }
  }

  func setStatus(_ text: String) { label.stringValue = text }

  func close() {
    border.orderOut(nil)
    bar.orderOut(nil)
  }

  /// Below the area, else above it, else inside along its bottom edge.
  static func barOrigin(rect: NSRect, size: NSSize, area: NSRect) -> NSPoint {
    let x = min(max(rect.midX - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
    var y = rect.minY - 10 - size.height
    if y < area.minY + 4 {
      y = rect.maxY + 10
      if y + size.height > area.maxY - 4 { y = max(rect.minY, area.minY) + 16 }
    }
    return NSPoint(x: x, y: y)
  }
}

// MARK: - Frames

private enum CaptureError: Error {
  case noDisplay
}

/// A ScreenCaptureKit stream of one area of one display, without the given
/// windows. Frames arrive on [queue], only those with new content.
@available(macOS 12.3, *)
private final class FrameStream: NSObject, SCStreamOutput, SCStreamDelegate {
  let queue = DispatchQueue(label: "speakly.capture-frames")
  var onFrame: (CMSampleBuffer) -> Void = { _ in }
  var onError: (Error) -> Void = { _ in }
  private var scStream: SCStream?
  private var stopped = false

  /// [rect] is global Cocoa coordinates on [screen]; [size] the frame size
  /// in pixels.
  func start(
    rect: NSRect, screen: NSScreen, size: (width: Int, height: Int), excluding windowIDs: [CGWindowID],
    showsCursor: Bool, fps: Int32, colorSpace: CFString?, completion: @escaping (Error?) -> Void
  ) {
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
      DispatchQueue.main.async {
        guard !self.stopped else { return completion(nil) }
        guard let content else { return completion(error ?? CaptureError.noDisplay) }
        guard let id = screen.displayID, let display = content.displays.first(where: { $0.displayID == id }) else {
          return completion(CaptureError.noDisplay)
        }
        let excluded = content.windows.filter { windowIDs.contains($0.windowID) }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        let config = SCStreamConfiguration()
        // Display-local points, top-left origin.
        config.sourceRect = CGRect(
          x: rect.minX - screen.frame.minX, y: screen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        config.width = size.width
        config.height = size.height
        config.pixelFormat = kCVPixelFormatType_32BGRA
        if let colorSpace { config.colorSpaceName = colorSpace }
        config.showsCursor = showsCursor
        config.minimumFrameInterval = CMTime(value: 1, timescale: fps)
        config.queueDepth = 8
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        do {
          try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
        } catch {
          return completion(error)
        }
        self.scStream = stream
        stream.startCapture { error in
          DispatchQueue.main.async { completion(error) }
        }
      }
    }
  }

  /// Stops; [done] runs on the main queue once no more frames come.
  func stop(_ done: @escaping () -> Void) {
    stopped = true
    guard let stream = scStream else { return done() }
    scStream = nil
    stream.stopCapture { _ in
      DispatchQueue.main.async(execute: done)
    }
  }

  func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, sampleBuffer.isValid, Self.isComplete(sampleBuffer) else { return }
    onFrame(sampleBuffer)
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) {
    DispatchQueue.main.async { self.onError(error) }
  }

  /// Idle frames (nothing changed) carry no image.
  private static func isComplete(_ sample: CMSampleBuffer) -> Bool {
    guard
      let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]],
      let raw = attachments.first?[.status] as? Int,
      let status = SCFrameStatus(rawValue: raw)
    else { return false }
    return status == .complete
  }
}

// MARK: - Scroll capture

/// Scroll capture (the original's `ScrollSession`): the region is sampled
/// every 250 ms and each sample goes to Dart, which stitches it on an isolate
/// (lib/core/clipboard/scroll_stitch.dart) and answers with the image height
/// and whether to stop; a sample is skipped while the previous one is still
/// being stitched. On finish Dart writes the raw image to a file, which
/// becomes a PNG on the clipboard. The pixels are the display's own, with no
/// colour conversion: the matcher's thresholds are raw channel deltas.
@available(macOS 12.3, *)
private final class ScrollCaptureSession {
  static let interval: TimeInterval = 0.25

  private let channel: FlutterMethodChannel
  private let rect: NSRect
  private let screen: NSScreen
  private let texts: [String: String]
  private let completion: (String, String?) -> Void
  private let scale: CGFloat
  private let space: CGColorSpace
  private let size: (width: Int, height: Int)
  private let stream = FrameStream()
  private var latest: CMSampleBuffer?  // stream.queue only
  private var chrome: CaptureChrome?
  private var timer: Timer?
  private var inFlight = false
  private var whenSent: (() -> Void)?
  private var ended = false

  init(
    channel: FlutterMethodChannel, rect: NSRect, screen: NSScreen, texts: [String: String],
    completion: @escaping (String, String?) -> Void
  ) {
    self.channel = channel
    self.rect = rect
    self.screen = screen
    self.texts = texts
    self.completion = completion
    scale = screen.backingScaleFactor
    space = screen.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
    size = (width: Int(rect.width * scale), height: Int(rect.height * scale))
  }

  func start() {
    guard !ended else { return }
    let chrome = CaptureChrome(
      rect: rect, screen: screen, color: .systemBlue, status: texts["hint"] ?? "",
      buttons: [
        (texts["done"] ?? "Done", { [weak self] in self?.finish() }),
        (texts["cancel"] ?? "Cancel", { [weak self] in self?.end("cancelled") }),
      ])
    self.chrome = chrome
    stream.onFrame = { [weak self] buffer in
      guard let self else { return }
      let first = self.latest == nil
      self.latest = buffer
      // The opening view is taken at once: waiting for the timer, a quick
      // scroll could carry it away before it is ever stitched.
      if first { DispatchQueue.main.async { self.sample() } }
    }
    stream.onError = { [weak self] error in
      NSLog("[ScreenCapture] scroll capture stream stopped: %@", "\(error)")
      self?.end("failed")
    }
    channel.invokeMethod("scrollBegin", arguments: nil)
    stream.start(
      rect: rect, screen: screen, size: size, excluding: chrome.windowIDs, showsCursor: false, fps: 15,
      colorSpace: nil
    ) { [weak self] error in
      guard let self, !self.ended else { return }
      if let error {
        NSLog("[ScreenCapture] scroll capture failed to start: %@", "\(error)")
        return self.end("failed")
      }
      self.timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
        self?.sample()
      }
    }
  }

  /// Sends the newest frame to Dart unless one is still being stitched.
  private func sample() {
    guard !ended, !inFlight else { return }
    inFlight = true
    stream.queue.async { [weak self] in
      guard let self else { return }
      let frame = self.latest.flatMap(Self.pack)
      DispatchQueue.main.async {
        guard let frame, !self.ended else { return self.sent() }
        let args: [String: Any] = [
          "width": frame.width, "height": frame.height, "data": FlutterStandardTypedData(bytes: frame.data),
        ]
        self.channel.invokeMethod("scrollFrame", arguments: args) { [weak self] reply in
          guard let self else { return }
          let m = reply as? [String: Any]
          if let rows = (m?["height"] as? NSNumber)?.intValue, !self.ended {
            self.chrome?.setStatus("↕ \(Int(CGFloat(rows) / self.scale)) px")
          }
          self.sent()
          if (m?["autoStop"] as? Bool) == true { self.finish() }
        }
      }
    }
  }

  private func sent() {
    inFlight = false
    let next = whenSent
    whenSent = nil
    next?()
  }

  /// Runs [f] once no frame is out with Dart.
  private func whenIdle(_ f: @escaping () -> Void) {
    if inFlight { whenSent = f } else { f() }
  }

  func finish() {
    guard !ended else { return }
    ended = true
    timer?.invalidate()
    timer = nil
    chrome?.setStatus("…")
    stream.stop { [self] in whenIdle { [self] in encode() } }
  }

  private func encode() {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("speakly-scroll-\(UUID().uuidString).raw")
    channel.invokeMethod("scrollFinish", arguments: ["path": url.path]) { [self] reply in
      let m = reply as? [String: Any]
      let w = (m?["width"] as? NSNumber)?.intValue ?? 0
      let h = (m?["height"] as? NSNumber)?.intValue ?? 0
      DispatchQueue.global(qos: .userInitiated).async { [self] in
        let png = w > 0 && h > 0 ? Self.png(raw: url, width: w, height: h, scale: scale, space: space) : nil
        try? FileManager.default.removeItem(at: url)
        DispatchQueue.main.async { [self] in
          NSLog("[ScreenCapture] scroll capture finished %dx%d", w, h)
          chrome?.close()
          chrome = nil
          guard let png else { return completion("failed", nil) }
          completion(ScreenCaptureChannel.writeImage(png) ? "done" : "failed", nil)
        }
      }
    }
  }

  private func end(_ status: String) {
    guard !ended else { return }
    ended = true
    timer?.invalidate()
    timer = nil
    stream.stop { [self] in
      whenIdle { [self] in
        channel.invokeMethod("scrollCancel", arguments: nil)
        chrome?.close()
        chrome = nil
        completion(status, nil)
      }
    }
  }

  /// The frame's BGRA pixels without row padding.
  private static func pack(_ sample: CMSampleBuffer) -> (width: Int, height: Int, data: Data)? {
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let w = CVPixelBufferGetWidth(buffer)
    let h = CVPixelBufferGetHeight(buffer)
    let stride = CVPixelBufferGetBytesPerRow(buffer)
    guard w > 0, h > 0 else { return nil }
    let rowBytes = w * 4
    var data = Data(count: rowBytes * h)
    data.withUnsafeMutableBytes { dst in
      for y in 0..<h { memcpy(dst.baseAddress! + y * rowBytes, base + y * stride, rowBytes) }
    }
    return (w, h, data)
  }

  /// Raw BGRA rows as PNG, sized in points at [scale].
  private static func png(raw url: URL, width: Int, height: Int, scale: CGFloat, space: CGColorSpace) -> Data? {
    guard let pixels = try? Data(contentsOf: url, options: .alwaysMapped), pixels.count >= width * height * 4,
      let provider = CGDataProvider(data: pixels as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
        bitmapInfo: CGBitmapInfo(
          rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { return nil }
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale)
    return rep.representation(using: .png, properties: [:])
  }
}

// MARK: - Recording

/// Writes ScreenCaptureKit frames to an H.264 .mov. Used on the stream's
/// queue only.
@available(macOS 12.3, *)
private final class RecordingWriter {
  private let writer: AVAssetWriter
  private let input: AVAssetWriterInput
  private var started = false
  private var last: CMSampleBuffer?

  init(url: URL, width: Int, height: Int) throws {
    writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
    ])
    input.expectsMediaDataInRealTime = true
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? CaptureError.noDisplay }
  }

  func append(_ sample: CMSampleBuffer) {
    guard writer.status == .writing else { return }
    if !started {
      writer.startSession(atSourceTime: sample.presentationTimeStamp)
      started = true
    }
    if input.isReadyForMoreMediaData, input.append(sample) { last = sample }
  }

  /// Ends the movie now, repeating the last frame if the screen has been
  /// still since (ScreenCaptureKit sends no frames then).
  func finish(_ done: @escaping (Bool) -> Void) {
    guard writer.status == .writing else { return done(false) }
    guard started, let last else {
      writer.cancelWriting()
      return done(false)
    }
    var end = last.presentationTimeStamp
    let now = CMClockGetTime(CMClockGetHostTimeClock())
    if now > end, input.isReadyForMoreMediaData {
      var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: now, decodeTimeStamp: .invalid)
      var copy: CMSampleBuffer?
      CMSampleBufferCreateCopyWithNewTiming(
        allocator: kCFAllocatorDefault, sampleBuffer: last, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
        sampleBufferOut: &copy)
      if let copy, input.append(copy) { end = now }
    }
    self.last = nil
    input.markAsFinished()
    writer.endSession(atSourceTime: end)
    writer.finishWriting { [writer] in done(writer.status == .completed) }
  }
}

@available(macOS 12.3, *)
private final class RecordingSession {
  private let rect: NSRect
  private let screen: NSScreen
  private let texts: [String: String]
  private let completion: (String, String?) -> Void
  private let url: URL
  private let size: (width: Int, height: Int)
  private let writer: RecordingWriter?
  private let stream = FrameStream()
  private var chrome: CaptureChrome?
  private var timer: Timer?
  private var ended = false

  init(rect: NSRect, screen: NSScreen, texts: [String: String], completion: @escaping (String, String?) -> Void) {
    self.rect = rect
    self.screen = screen
    self.texts = texts
    self.completion = completion
    // H.264 wants even sizes and is unhappy much past 4K.
    let scale = min(screen.backingScaleFactor, 3840 / max(rect.width, rect.height))
    size = (width: max(2, Int(rect.width * scale) & ~1), height: max(2, Int(rect.height * scale) & ~1))
    url = RecordingSession.outputURL()
    do {
      writer = try RecordingWriter(url: url, width: size.width, height: size.height)
    } catch {
      NSLog("[ScreenCapture] recording writer failed: %@", "\(error)")
      writer = nil
    }
  }

  private static func outputURL() -> URL {
    let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
      ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies")
    let dir = movies.appendingPathComponent("Speakly", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH.mm.ss"
    return dir.appendingPathComponent("Speakly Recording \(f.string(from: Date())).mov")
  }

  func start() {
    guard !ended else { return }
    guard let writer else {
      ended = true
      return completion("failed", nil)
    }
    let chrome = CaptureChrome(
      rect: rect, screen: screen, color: .systemRed, status: "● 00:00",
      buttons: [(texts["stop"] ?? "Stop", { [weak self] in self?.finish() })])
    self.chrome = chrome
    stream.onFrame = { sample in writer.append(sample) }
    stream.onError = { [weak self] error in
      NSLog("[ScreenCapture] recording stream stopped: %@", "\(error)")
      self?.finish()
    }
    stream.start(
      rect: rect, screen: screen, size: size, excluding: chrome.windowIDs, showsCursor: true, fps: 30,
      colorSpace: CGColorSpace.sRGB
    ) {
      [weak self] error in
      guard let self, !self.ended else { return }
      if let error {
        NSLog("[ScreenCapture] recording failed to start: %@", "\(error)")
        return self.finish()
      }
      let began = Date()
      self.timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
        let s = Int(Date().timeIntervalSince(began))
        self?.chrome?.setStatus(String(format: "● %02d:%02d", s / 60, s % 60))
      }
    }
  }

  /// Stops; a recording without frames is deleted and reported as failed.
  func finish() {
    guard !ended else { return }
    ended = true
    timer?.invalidate()
    timer = nil
    chrome?.setStatus("…")
    stream.stop { [self] in
      stream.queue.async { [self] in
        guard let writer else { return DispatchQueue.main.async { self.done(false) } }
        writer.finish { ok in DispatchQueue.main.async { self.done(ok) } }
      }
    }
  }

  private func done(_ ok: Bool) {
    chrome?.close()
    chrome = nil
    guard ok else {
      try? FileManager.default.removeItem(at: url)
      return completion("failed", nil)
    }
    _ = ScreenCaptureChannel.writeFile(url)
    completion("done", url.path)
  }
}
