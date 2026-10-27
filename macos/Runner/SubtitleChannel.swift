import Cocoa
import FlutterMacOS

/// `audar/live_translate/subtitle`: the original's floating subtitle window
/// (`FloatingSubtitleWindow`) for Live Translation — a dark translucent strip
/// over every app and Space showing the latest sentences (the original small
/// and gray, the translation large and white), with the timer, Pause/Resume,
/// End, Open app and close.
///
/// Dart → native: `show {lines: [{original, translation}], partial, paused,
/// elapsed, fontScale, showOriginal, showTranslation, emptyHint, pauseLabel,
/// resumeLabel, endLabel, openAppLabel}` (also updates it), `hide`.
/// Native → Dart: `pause`, `end`, `openApp`, `close`.
///
/// Like the original, the main window gets out of the way when the strip
/// appears and comes back for End / Open app / close.
final class SubtitleChannel {
  private let channel: FlutterMethodChannel
  private let showMainWindow: () -> Void
  private let hideMainWindow: () -> Void
  private lazy var panel: SubtitlePanel = SubtitlePanel { [weak self] action in
    guard let self else { return }
    if action != "pause" {
      self.panel.orderOut(nil)
      self.showMainWindow()
    }
    self.channel.invokeMethod(action, arguments: nil)
  }

  init(messenger: FlutterBinaryMessenger, showMainWindow: @escaping () -> Void, hideMainWindow: @escaping () -> Void) {
    self.showMainWindow = showMainWindow
    self.hideMainWindow = hideMainWindow
    channel = FlutterMethodChannel(name: "audar/live_translate/subtitle", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "show":
      let wasVisible = panel.isVisible
      if !wasVisible { panel.following = true }
      panel.update(call.arguments as? [String: Any] ?? [:])
      if !wasVisible {
        panel.present()
        hideMainWindow()
      }
      result(nil)
    case "hide":
      panel.orderOut(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

private final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

private final class StripButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class SubtitlePanel: NSPanel {
  static let defaultSize = NSSize(width: 760, height: 200)

  private var send: (String) -> Void = { _ in }
  private let effect = NSVisualEffectView()
  private let dot = NSView()
  private let timerLabel = NSTextField(labelWithString: "00:00")
  private let pauseButton = StripButton()
  private let endButton = StripButton()
  private let openButton = StripButton()
  private let closeButton = StripButton()
  private let scroll = NSScrollView()
  // TextKit 1: TextKit 2 (the default from macOS 13) only estimates the
  // height of text it has not laid out, so scrolling to the end of a long
  // translation stopped short and the strip stopped following.
  private let text = NSTextView(usingTextLayoutManager: false)
  private var placed = false

  /// Whether the strip keeps the newest line in view; only the user's own
  /// scrolling changes it, not text growing under a stale scroll position.
  var following = true

  convenience init(send: @escaping (String) -> Void) {
    self.init(
      contentRect: NSRect(origin: .zero, size: SubtitlePanel.defaultSize),
      styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: true)
    self.send = send
    isFloatingPanel = true
    level = .statusBar
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    isMovableByWindowBackground = true
    minSize = NSSize(width: 360, height: 100)
    maxSize = NSSize(width: 1400, height: 600)
    appearance = NSAppearance(named: .darkAqua)
    build()
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  private func build() {
    let root = FlippedView(frame: NSRect(origin: .zero, size: Self.defaultSize))
    root.autoresizingMask = [.width, .height]
    contentView = root

    effect.frame = root.bounds
    effect.autoresizingMask = [.width, .height]
    effect.material = .hudWindow
    effect.blendingMode = .behindWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.cornerRadius = 14
    effect.layer?.masksToBounds = true
    root.addSubview(effect)

    let bar = FlippedView(frame: NSRect(x: 0, y: 0, width: root.bounds.width, height: 34))
    bar.autoresizingMask = [.width]
    root.addSubview(bar)

    dot.wantsLayer = true
    dot.layer?.cornerRadius = 3.5
    dot.frame = NSRect(x: 16, y: 14, width: 7, height: 7)
    bar.addSubview(dot)
    timerLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    timerLabel.textColor = NSColor(white: 1, alpha: 0.6)
    timerLabel.frame = NSRect(x: 30, y: 9, width: 80, height: 16)
    bar.addSubview(timerLabel)

    var x = bar.bounds.width - 12
    for (button, symbol, action) in [
      (closeButton, "xmark", #selector(closeClicked)),
      (openButton, "macwindow", #selector(openClicked)),
      (endButton, "stop.fill", #selector(endClicked)),
      (pauseButton, "pause.fill", #selector(pauseClicked)),
    ] {
      button.isBordered = false
      button.bezelStyle = .regularSquare
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      button.imagePosition = .imageOnly
      button.contentTintColor = symbol == "stop.fill" ? .systemRed : NSColor(white: 1, alpha: 0.8)
      button.target = self
      button.action = action
      x -= 26
      button.frame = NSRect(x: x, y: 6, width: 24, height: 22)
      button.autoresizingMask = [.minXMargin]
      bar.addSubview(button)
      x -= 2
    }

    scroll.frame = NSRect(x: 0, y: 34, width: root.bounds.width, height: root.bounds.height - 34)
    scroll.autoresizingMask = [.width, .height]
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    // Room under the newest line (textContainerInset would add it on top too).
    scroll.automaticallyAdjustsContentInsets = false
    scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 14, right: 0)
    text.isEditable = false
    text.isSelectable = false
    text.drawsBackground = false
    text.textContainerInset = NSSize(width: 18, height: 4)
    // NSTextView() starts at zero size, and with widthTracksTextView its
    // container would stay 0 pt wide and lay out nothing: size it to the
    // scroll view and let it grow downwards only.
    let content = scroll.contentSize
    text.frame = NSRect(origin: .zero, size: content)
    text.minSize = NSSize(width: 0, height: content.height)
    text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    text.isVerticallyResizable = true
    text.isHorizontallyResizable = false
    text.autoresizingMask = [.width]
    text.textContainer?.containerSize = NSSize(width: content.width, height: CGFloat.greatestFiniteMagnitude)
    text.textContainer?.widthTracksTextView = true
    scroll.documentView = text
    root.addSubview(scroll)
    NotificationCenter.default.addObserver(
      self, selector: #selector(userScrolled), name: NSScrollView.didLiveScrollNotification, object: scroll)
  }

  @objc private func userScrolled() {
    following = scroll.contentView.bounds.maxY >= text.frame.height - 24
  }

  /// Bottom centre of the screen under the pointer, 120 pt above the Dock
  /// (original placement); kept where the user moves it afterwards.
  func present() {
    if !placed {
      let mouse = NSEvent.mouseLocation
      let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
      if let area = screen?.visibleFrame {
        setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.minY + 120))
      }
      placed = true
    }
    orderFrontRegardless()
  }

  func update(_ args: [String: Any]) {
    let paused = args["paused"] as? Bool ?? false
    let elapsed = (args["elapsed"] as? NSNumber)?.intValue ?? 0
    let scale = CGFloat((args["fontScale"] as? NSNumber)?.doubleValue ?? 1)
    let showOriginal = args["showOriginal"] as? Bool ?? true
    let showTranslation = args["showTranslation"] as? Bool ?? true
    let lines = (args["lines"] as? [[String: Any]] ?? []).map {
      ($0["original"] as? String ?? "", $0["translation"] as? String ?? "")
    }
    let partial = args["partial"] as? String ?? ""

    dot.layer?.backgroundColor = (paused ? NSColor(white: 1, alpha: 0.35) : NSColor.systemGreen).cgColor
    let h = elapsed / 3600, m = elapsed % 3600 / 60, s = elapsed % 60
    timerLabel.stringValue = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    pauseButton.image = NSImage(systemSymbolName: paused ? "play.fill" : "pause.fill", accessibilityDescription: nil)
    pauseButton.toolTip = (paused ? args["resumeLabel"] : args["pauseLabel"]) as? String
    endButton.toolTip = args["endLabel"] as? String
    openButton.toolTip = args["openAppLabel"] as? String

    let small = NSFont.systemFont(ofSize: 14 * scale)
    let large = NSFont.systemFont(ofSize: 18 * scale, weight: .medium)
    let gray = NSColor(white: 1, alpha: 0.55)
    let white = NSColor.white
    let para = NSMutableParagraphStyle()
    para.paragraphSpacing = 4 * scale
    let out = NSMutableAttributedString()
    func add(_ s: String, _ font: NSFont, _ color: NSColor) {
      if out.length > 0 { out.append(NSAttributedString(string: "\n")) }
      out.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para]))
    }
    for (original, translation) in lines {
      let hasTranslation = showTranslation && !translation.isEmpty
      if hasTranslation {
        if showOriginal { add(original, small, gray) }
        add(translation, large, white)
      } else {
        add(original, large, white)
      }
    }
    if !partial.isEmpty { add(partial + " ••", showTranslation ? small : large, gray) }
    if out.length == 0 { add(args["emptyHint"] as? String ?? "", small, gray) }

    text.textStorage?.setAttributedString(out)
    if let container = text.textContainer { text.layoutManager?.ensureLayout(for: container) }
    text.sizeToFit()
    if following { scrollToEnd() }
  }

  private func scrollToEnd() {
    // The laid-out text, not the frame: minSize keeps the frame at least as
    // tall as the strip, and short text should not scroll by the padding.
    var height = text.frame.height
    if let lm = text.layoutManager, let container = text.textContainer {
      height = lm.usedRect(for: container).height + text.textContainerInset.height * 2
    }
    let clip = scroll.contentView
    let y = height + scroll.contentInsets.bottom - clip.bounds.height
    clip.scroll(to: NSPoint(x: 0, y: max(0, y)))
    scroll.reflectScrolledClipView(clip)
  }

  @objc private func pauseClicked() { send("pause") }
  @objc private func endClicked() { send("end") }
  @objc private func openClicked() { send("openApp") }
  @objc private func closeClicked() { send("close") }
}
