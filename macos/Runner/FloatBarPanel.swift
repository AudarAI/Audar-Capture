import Cocoa
import FlutterMacOS

/// `speakly/floatbar`: the recording capsule shown over other apps while
/// Speakly's own window is hidden or in the background (original FloatBar /
/// `RecordingTipWindow`). Dart decides what it says and when it goes away
/// (`update {phase, label, text, level}`, `hide`); this side only draws it and keeps
/// it off screen while the main window is frontmost, where the in-app FloatBar
/// already shows the same state. While recording, `text` carries the live
/// transcript, which replaces the status label (original
/// `floatbar-middle-result`).
final class FloatBarChannel {
  private let channel: FlutterMethodChannel
  private weak var mainWindow: NSWindow?
  private let panel = FloatBarPanel()
  private var wanted = false
  private var observers: [NSObjectProtocol] = []

  init(messenger: FlutterBinaryMessenger, mainWindow: NSWindow) {
    self.mainWindow = mainWindow
    channel = FlutterMethodChannel(name: "speakly/floatbar", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    let center = NotificationCenter.default
    for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
      observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.sync() })
    }
  }

  deinit {
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "update":
      panel.render(
        phase: args["phase"] as? String ?? "idle",
        label: args["label"] as? String ?? "",
        text: args["text"] as? String ?? "",
        level: CGFloat((args["level"] as? NSNumber)?.doubleValue ?? 0))
      wanted = true
      sync()
      result(nil)
    case "hide":
      wanted = false
      sync()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private var mainWindowInFront: Bool { NSApp.isActive && mainWindow?.isVisible == true }

  private func sync() {
    if wanted && !mainWindowInFront {
      panel.present()
    } else {
      panel.orderOut(nil)
    }
  }
}

/// Borderless, non-activating, click-through capsule on every Space, centred
/// at the bottom of the screen under the pointer. Drawn like the original HUD:
/// #1A1A1A fill, #606366 hairline, 16 pt corners, white type and waveform.
final class FloatBarPanel: NSPanel {
  static let height: CGFloat = 36
  /// The original capsule sits 2 pt above the bottom of a 100 pt tip window
  /// whose top is 106 pt above the work-area floor: 106 − 100 + 2 = 8 pt.
  static let bottomGap: CGFloat = 8
  static let maxWidth: CGFloat = 420
  /// Widest the live transcript gets (original middle result: 255 px).
  static let maxTranscriptWidth: CGFloat = 255

  private let background = NSView()
  private let icon = NSImageView()
  private let meter = LevelMeterView()
  private let label = NSTextField(labelWithString: "")
  private var showMeter = false
  private var showingTranscript = false

  convenience init() {
    self.init(
      contentRect: NSRect(x: 0, y: 0, width: 160, height: FloatBarPanel.height),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isFloatingPanel = true
    level = .statusBar
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    ignoresMouseEvents = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false

    appearance = NSAppearance(named: .darkAqua)
    background.wantsLayer = true
    background.layer?.backgroundColor = NSColor(srgbRed: 0x1A / 255, green: 0x1A / 255, blue: 0x1A / 255, alpha: 1).cgColor
    background.layer?.borderColor = NSColor(srgbRed: 0x60 / 255, green: 0x63 / 255, blue: 0x66 / 255, alpha: 1).cgColor
    background.layer?.borderWidth = 1
    background.layer?.cornerRadius = 16
    background.layer?.masksToBounds = true
    contentView = background
    label.font = .systemFont(ofSize: 13, weight: .medium)
    label.textColor = NSColor.white.withAlphaComponent(0.92)
    label.lineBreakMode = .byTruncatingTail
    label.maximumNumberOfLines = 1
    icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
    for view in [icon, meter, label] as [NSView] { background.addSubview(view) }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  func render(phase: String, label status: String, text transcript: String, level: CGFloat) {
    let (symbol, tint) = Self.symbol(for: phase)
    icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: status)
    icon.contentTintColor = tint
    // The live transcript keeps its newest words visible: one line, cut at the head.
    showingTranscript = phase == "recording" && !transcript.isEmpty
    label.stringValue = showingTranscript ? transcript.replacingOccurrences(of: "\n", with: " ") : status
    label.lineBreakMode = showingTranscript ? .byTruncatingHead : .byTruncatingTail
    showMeter = phase == "recording"
    meter.isHidden = !showMeter
    meter.level = level
    layoutCapsule()
  }

  private static func symbol(for phase: String) -> (String, NSColor) {
    switch phase {
    case "recording": return ("mic.fill", .systemRed)
    case "thinking": return ("sparkles", .white)
    case "done": return ("checkmark", .systemGreen)
    case "popup": return ("doc.on.clipboard", .white)
    case "cancelled": return ("xmark", NSColor.white.withAlphaComponent(0.6))
    case "error": return ("exclamationmark.circle", .systemOrange)
    default: return ("mic", .white)
    }
  }

  private func layoutCapsule() {
    let pad: CGFloat = 14, gap: CGFloat = 8, iconSize: CGFloat = 18
    let meterWidth = showMeter ? LevelMeterView.width + gap : 0
    let fixed = pad + iconSize + gap + meterWidth + pad
    let maxText = showingTranscript ? Self.maxTranscriptWidth : Self.maxWidth - fixed
    let textWidth = min(ceil(label.intrinsicContentSize.width), maxText)
    let width = fixed + max(textWidth, 0)
    var x = pad
    icon.frame = NSRect(x: x, y: (Self.height - iconSize) / 2, width: iconSize, height: iconSize)
    x += iconSize + gap
    if showMeter {
      meter.frame = NSRect(x: x, y: 0, width: LevelMeterView.width, height: Self.height)
      x += meterWidth
    }
    let textHeight = ceil(label.intrinsicContentSize.height)
    label.frame = NSRect(x: x, y: (Self.height - textHeight) / 2, width: textWidth, height: textHeight)
    if frame.width != width { setFrame(slot(width: width), display: true) }
  }

  /// Bottom-centred on the screen under the pointer (`floatBarSlot`).
  private func slot(width: CGFloat) -> NSRect {
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    let area = screen?.visibleFrame ?? .zero
    return NSRect(
      x: area.minX + floor((area.width - width) / 2), y: area.minY + Self.bottomGap, width: width, height: Self.height)
  }

  func present() {
    if !isVisible { setFrame(slot(width: frame.width), display: true) }
    orderFrontRegardless()
  }
}

/// Nine 3 pt white bars whose heights follow the input level (same shape as
/// the in-app `Waveform` in lib/ui/float_bar.dart).
final class LevelMeterView: NSView {
  private static let shape: [CGFloat] = [0.30, 0.52, 0.78, 0.95, 1.0, 0.86, 0.64, 0.44, 0.26]
  static let width: CGFloat = CGFloat(shape.count) * 6 - 3

  var level: CGFloat = 0 {
    didSet { needsDisplay = true }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.white.setFill()
    let clamped = max(0, min(1, level))
    for (i, s) in Self.shape.enumerated() {
      let h = 2 + 18 * clamped * s
      let rect = NSRect(x: CGFloat(i) * 6, y: (bounds.height - h) / 2, width: 3, height: h)
      NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5).fill()
    }
  }
}
