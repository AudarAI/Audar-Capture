import Cocoa
import FlutterMacOS
import Security

/// `speakly/permissions/helper` for lib/platform/permission_helper_panel.dart:
/// the "drag the app into the list" panel (original `PermissionDragHelperWindow`)
/// and launch diagnostics. Rects cross the channel in global points with a
/// top-left origin (CoreGraphics / Electron convention); Dart decides placement.
final class PermissionHelperChannel {
  private let channel: FlutterMethodChannel
  private lazy var panel = DragHelperPanel { [weak self] in
    self?.channel.invokeMethod("dragHelperClosed", arguments: nil)
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/permissions/helper", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "dragHelperProbe":
      result(DragHelperGeometry.probe())
    case "dragHelperShow":
      panel.show(DragHelperTexts(args), frame: DragHelperGeometry.rect(args["frame"]))
      result(nil)
    case "dragHelperSetFrame":
      if let frame = DragHelperGeometry.rect(args) { panel.place(frame) }
      result(nil)
    case "dragHelperHide":
      panel.hide()
      result(nil)
    case "launchDiagnostics":
      result(LaunchDiagnostics.current())
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

struct DragHelperTexts {
  let instruction, hint, dragLabel, appName, closeLabel: String

  init(_ args: [String: Any]) {
    instruction = args["instruction"] as? String ?? ""
    hint = args["hint"] as? String ?? ""
    dragLabel = args["dragLabel"] as? String ?? ""
    appName = args["appName"] as? String ?? ""
    closeLabel = args["closeLabel"] as? String ?? ""
  }
}

// MARK: - Geometry

enum DragHelperGeometry {
  /// System Settings (Ventura+) and System Preferences share this bundle id.
  static let settingsBundleId = "com.apple.systempreferences"

  static func rect(_ value: Any?) -> CGRect? {
    guard let m = value as? [String: Any],
      let x = (m["x"] as? NSNumber)?.doubleValue, let y = (m["y"] as? NSNumber)?.doubleValue,
      let w = (m["width"] as? NSNumber)?.doubleValue, let h = (m["height"] as? NSNumber)?.doubleValue
    else { return nil }
    return CGRect(x: x, y: y, width: w, height: h)
  }

  static func json(_ r: CGRect) -> [String: Any] {
    ["x": Double(r.minX), "y": Double(r.minY), "width": Double(r.width), "height": Double(r.height)]
  }

  /// `{target?, workArea}`: the System Settings window and the work area of
  /// its display (or of the display under the pointer).
  static func probe() -> [String: Any] {
    let target = systemSettingsFrame()
    let display = target.flatMap { screen(containing: $0) } ?? screenUnderPointer() ?? NSScreen.main
    var out: [String: Any] = ["workArea": json(cgRect(fromCocoa: display?.visibleFrame ?? .zero))]
    if let target { out["target"] = json(target) }
    return out
  }

  /// Largest on-screen, layer-0 window owned by System Settings. Window bounds
  /// and owner pids need neither Screen Recording nor Accessibility.
  static func systemSettingsFrame() -> CGRect? {
    let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: settingsBundleId)
      .map(\.processIdentifier))
    guard !pids.isEmpty,
      let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return nil }
    var best: CGRect?
    var bestArea: CGFloat = 0
    for info in list {
      guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
        let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pids.contains(pid),
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
        frame.width > 0, frame.height > 0
      else { continue }
      let area = frame.width * frame.height
      if area > bestArea {
        bestArea = area
        best = frame
      }
    }
    return best
  }

  private static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

  static func cgRect(fromCocoa r: NSRect) -> CGRect {
    CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
  }

  static func cocoaRect(fromCG r: CGRect) -> NSRect {
    NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
  }

  private static func screen(containing r: CGRect) -> NSScreen? {
    let c = cocoaRect(fromCG: r)
    func overlap(_ s: NSScreen) -> CGFloat {
      let i = s.frame.intersection(c)
      return i.isNull ? 0 : i.width * i.height
    }
    guard let s = NSScreen.screens.max(by: { overlap($0) < overlap($1) }), overlap(s) > 0 else { return nil }
    return s
  }

  private static func screenUnderPointer() -> NSScreen? {
    let p = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }
  }
}

// MARK: - Panel

/// Floating, never-focused panel above System Settings. It is click-through
/// except over the chip and the close button, so the list and switches under
/// it stay usable; while a drag runs it is click-through entirely so the drop
/// lands on System Settings rather than on the panel.
final class DragHelperPanel: NSObject {
  static let size = NSSize(width: 460, height: 176)

  private let onClose: () -> Void
  private var window: NSPanel?
  private var hotViews: [NSView] = []
  private var tracking: Timer?
  private var dragging = false

  init(onClose: @escaping () -> Void) {
    self.onClose = onClose
  }

  func show(_ texts: DragHelperTexts, frame: CGRect?) {
    let w = window ?? makeWindow()
    window = w
    w.contentView = makeContent(texts)
    if let frame { place(frame) }
    dragging = false
    w.ignoresMouseEvents = true
    w.orderFrontRegardless()
    startTracking()
  }

  func place(_ frame: CGRect) {
    window?.setFrame(DragHelperGeometry.cocoaRect(fromCG: frame), display: true)
  }

  func hide() {
    tracking?.invalidate()
    tracking = nil
    window?.orderOut(nil)
  }

  @objc private func closeClicked() {
    hide()
    onClose()
  }

  private func makeWindow() -> NSPanel {
    let p = NSPanel(
      contentRect: NSRect(origin: .zero, size: Self.size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    p.isFloatingPanel = true
    p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = false
    // Our app is in the background while System Settings is in front.
    p.hidesOnDeactivate = false
    p.isReleasedWhenClosed = false
    p.ignoresMouseEvents = true
    return p
  }

  /// Hover tracking: a click-through window gets no mouse events, so poll
  /// the pointer and take events only while it is over the chip or close.
  private func startTracking() {
    tracking?.invalidate()
    let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.updateInteractive() }
    RunLoop.main.add(t, forMode: .common)
    tracking = t
  }

  private func updateInteractive() {
    guard let w = window, w.isVisible else { return }
    let p = NSEvent.mouseLocation
    let overHot = hotViews.contains { v in
      w.convertToScreen(v.convert(v.bounds, to: nil)).contains(p)
    }
    let interactive = !dragging && overHot
    if w.ignoresMouseEvents == interactive { w.ignoresMouseEvents = !interactive }
  }

  private func makeContent(_ t: DragHelperTexts) -> NSView {
    let root = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.size))
    root.material = .hudWindow
    root.blendingMode = .behindWindow
    root.state = .active
    root.wantsLayer = true
    root.layer?.cornerRadius = 14
    root.layer?.masksToBounds = true

    let arrow = NSImageView(image: NSImage(systemSymbolName: "arrow.up", accessibilityDescription: nil) ?? NSImage())
    arrow.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 20, weight: .heavy)
    arrow.contentTintColor = .controlAccentColor
    let instruction = NSTextField(wrappingLabelWithString: t.instruction)
    instruction.font = .systemFont(ofSize: 13, weight: .semibold)
    let top = NSStackView(views: [arrow, instruction])
    top.alignment = .centerY
    top.spacing = 8

    let chip = DragChipView(appName: t.appName, dragLabel: t.dragLabel)
    chip.onDragStateChanged = { [weak self] active in
      self?.dragging = active
      if active { self?.window?.ignoresMouseEvents = true }
    }

    let hint = NSTextField(wrappingLabelWithString: t.hint)
    hint.font = .systemFont(ofSize: 11)
    hint.textColor = .secondaryLabelColor

    let stack = NSStackView(views: [top, chip, hint])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    root.addSubview(stack)

    let close = FirstMouseButton(
      image: NSImage(systemSymbolName: "xmark", accessibilityDescription: t.closeLabel) ?? NSImage(),
      target: self, action: #selector(closeClicked))
    close.isBordered = false
    close.toolTip = t.closeLabel
    close.translatesAutoresizingMaskIntoConstraints = false
    root.addSubview(close)

    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
      stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -36),
      stack.centerYAnchor.constraint(equalTo: root.centerYAnchor),
      instruction.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
      hint.widthAnchor.constraint(lessThanOrEqualToConstant: 400),
      chip.heightAnchor.constraint(equalToConstant: 44),
      chip.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
      close.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
      close.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
      close.widthAnchor.constraint(equalToConstant: 18),
      close.heightAnchor.constraint(equalToConstant: 18),
    ])
    hotViews = [chip, close]
    return root
  }
}

/// Clicks reach it although our app is not active.
private final class FirstMouseButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// App icon + name + "Drag" pill. Dragging it starts a file drag of the
/// running `.app` bundle, which the System Settings privacy lists accept.
private final class DragChipView: NSView, NSDraggingSource {
  var onDragStateChanged: ((Bool) -> Void)?
  private let bundleURL = Bundle.main.bundleURL
  private var mouseDownEvent: NSEvent?

  init(appName: String, dragLabel: String) {
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = 10
    layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.9).cgColor
    layer?.borderWidth = 1
    layer?.borderColor = NSColor.separatorColor.cgColor

    let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: bundleURL.path))
    icon.translatesAutoresizingMaskIntoConstraints = false
    let name = NSTextField(labelWithString: appName)
    name.font = .systemFont(ofSize: 13, weight: .medium)
    let pill = NSTextField(labelWithString: dragLabel)
    pill.font = .systemFont(ofSize: 11, weight: .semibold)
    pill.textColor = .white
    pill.wantsLayer = true
    pill.drawsBackground = true
    pill.backgroundColor = .controlAccentColor
    pill.alignment = .center
    pill.layer?.cornerRadius = 6
    pill.layer?.masksToBounds = true

    let row = NSStackView(views: [icon, name, NSView(), pill])
    row.alignment = .centerY
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 28),
      icon.heightAnchor.constraint(equalToConstant: 28),
      pill.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
      row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      row.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

  // Subviews must not swallow the drag.
  override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

  override func mouseDown(with event: NSEvent) { mouseDownEvent = event }

  override func mouseDragged(with event: NSEvent) {
    guard let down = mouseDownEvent else { return }
    mouseDownEvent = nil
    let image = NSWorkspace.shared.icon(forFile: bundleURL.path)
    image.size = NSSize(width: 48, height: 48)
    let p = convert(down.locationInWindow, from: nil)
    let item = NSDraggingItem(pasteboardWriter: bundleURL as NSURL)
    item.setDraggingFrame(NSRect(x: p.x - 24, y: p.y - 24, width: 48, height: 48), contents: image)
    onDragStateChanged?(true)
    beginDraggingSession(with: [item], event: down, source: self)
  }

  func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
    -> NSDragOperation
  {
    context == .outsideApplication ? [.copy, .link, .generic] : []
  }

  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    onDragStateChanged?(false)
  }
}

// MARK: - Launch diagnostics

/// Why TCC may not be able to grant this process anything (typically a debug run).
enum LaunchDiagnostics {
  private typealias ResponsibleForPid = @convention(c) (pid_t) -> pid_t

  static func current() -> [String: Any] {
    var out: [String: Any] = [
      "bundlePath": Bundle.main.bundlePath,
      "sandboxed": ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil,
      "adHocSigned": isAdHocSigned(),
    ]
    if let app = responsibleAppName() { out["responsibleApp"] = app }
    return out
  }

  /// TCC charges requests to the "responsible" process. An app started from a
  /// terminal or IDE as a plain child (as `flutter run` does) is not
  /// responsible for itself, so its grants live on the terminal/IDE.
  private static func responsibleAppName() -> String? {
    // RTLD_DEFAULT is ((void *)-2) on Darwin.
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
    else { return nil }
    let responsibleFor = unsafeBitCast(sym, to: ResponsibleForPid.self)
    let me = getpid()
    let pid = responsibleFor(me)
    guard pid > 0, pid != me else { return nil }
    return NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid \(pid)"
  }

  /// Ad-hoc ("Sign to Run Locally") signatures change with every build.
  private static func isAdHocSigned() -> Bool {
    var code: SecCode?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
    var staticCode: SecStaticCode?
    guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
    var info: CFDictionary?
    guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
      == errSecSuccess,
      let dict = info as? [String: Any]
    else { return false }
    let flags = (dict[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
    return flags & 0x0002 != 0  // kSecCodeSignatureAdhoc
  }
}
