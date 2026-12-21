import AVFoundation
import Cocoa
import FlutterMacOS

/// `audar/tray`: the menu bar item, close- and
/// minimise-to-tray, and the one-time tray hint for lib/platform/app_tray.dart.
///
/// Left click toggles the main window, right click (or ctrl-click) opens a
/// menu built fresh each time from the state Dart last sent with `setMenu`
/// (localised labels, stats and version text, selected microphone). The
/// microphone list itself is enumerated here on every open, with the same
/// device ids the `record` plugin uses (`AVCaptureDevice.uniqueID`).
///
/// Dart → native: `setMenu`, `setRecording {recording}`, `setOptions
/// {autoHideDockIcon}`, `showHint {title, description, settingsHint,
/// openSettings, dismiss}`, `showWindow`, `hideWindow`.
/// Native → Dart: `openSettings`, `selectMicrophone {id, label}` (`''` =
/// auto-detect), `hiddenToTray` (the user closed or minimised the window).
final class TrayController: NSObject, NSWindowDelegate {
  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?
  private var statusItem: NSStatusItem?
  private var recording = false
  private var menuState: [String: Any] = [
    "show": "Show Window",
    "hide": "Hide Window",
    "openSettings": "Open Settings",
    "quit": "Quit Audar Capture",
    "tooltip": "Audar Capture",
  ]
  private lazy var hint = TrayHintPopover { [weak self] in self?.openSettings() }

  /// Hide the Dock icon together with the window (`autoHideDockIcon`).
  private var autoHideDockIcon = true

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "audar/tray", binaryMessenger: messenger)
    super.init()
    window.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    installStatusItem()
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "setMenu":
      menuState = args
      statusItem?.button?.toolTip = text("tooltip")
      result(nil)
    case "setRecording":
      recording = args["recording"] as? Bool ?? false
      updateIcon()
      result(nil)
    case "setOptions":
      autoHideDockIcon = args["autoHideDockIcon"] as? Bool ?? true
      if window?.isVisible == false { applyDockPolicy() }
      result(nil)
    case "showHint":
      if let button = statusItem?.button { hint.show(TrayHintTexts(args), from: button) }
      result(nil)
    case "showWindow":
      showWindow()
      result(nil)
    case "hideWindow":
      hideWindow()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func text(_ key: String) -> String { menuState[key] as? String ?? "" }

  // MARK: Status item

  private func installStatusItem() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    statusItem = item
    guard let button = item.button else { return }
    button.target = self
    button.action = #selector(statusItemClicked)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    button.toolTip = text("tooltip")
    updateIcon()
  }

  private func updateIcon() {
    // Idle: the Audar Capture mark (Assets.xcassets/StatusBarIcon, a template
    // image). Recording or processing: the filled microphone, so the state stays
    // obvious at a glance.
    let image = recording
      ? NSImage(systemSymbolName: "mic.fill", accessibilityDescription: text("tooltip"))
      : NSImage(named: "StatusBarIcon") ?? NSImage(systemSymbolName: "mic", accessibilityDescription: text("tooltip"))
    image?.isTemplate = true
    statusItem?.button?.image = image
  }

  @objc private func statusItemClicked() {
    hint.close()
    let event = NSApp.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
      popUpMenu()
    } else {
      toggleWindow()
    }
  }

  /// Show/Hide, Open Settings · Select Microphone ▸ · Time Saved, Word Count
  /// (disabled) · Version (disabled) · Quit.
  private func popUpMenu() {
    let menu = NSMenu()
    menu.autoenablesItems = false
    let visible = window?.isVisible == true
    menu.addItem(item(text(visible ? "hide" : "show"), #selector(toggleWindow)))
    menu.addItem(item(text("openSettings"), #selector(openSettings)))
    menu.addItem(.separator())
    let mics = NSMenuItem(title: text("microphone"), action: nil, keyEquivalent: "")
    mics.submenu = microphoneMenu()
    menu.addItem(mics)
    menu.addItem(.separator())
    menu.addItem(disabled(text("timeSaved")))
    menu.addItem(disabled(text("wordCount")))
    menu.addItem(.separator())
    menu.addItem(disabled(text("version")))
    menu.addItem(.separator())
    menu.addItem(item(text("quit"), #selector(quit)))
    // Assigning the menu only for this click keeps left click free for toggling.
    statusItem?.menu = menu
    statusItem?.button?.performClick(nil)
    statusItem?.menu = nil
  }

  private func microphoneMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    let selected = menuState["selectedMicrophone"] as? String ?? ""
    let devices = Self.inputDevices()
    let auto = item(text("micAutoDetect"), #selector(microphoneChosen(_:)))
    auto.representedObject = ""
    // A remembered device that is unplugged falls back to auto-detect.
    auto.state = selected.isEmpty || !devices.contains { $0.uniqueID == selected } ? .on : .off
    menu.addItem(auto)
    menu.addItem(.separator())
    if devices.isEmpty {
      menu.addItem(disabled(text("noMicDevices")))
    }
    let defaultId = AVCaptureDevice.default(for: .audio)?.uniqueID
    for device in devices {
      var title = device.localizedName
      if device.uniqueID == defaultId { title += " (\(text("micDefault")))" }
      let entry = item(title, #selector(microphoneChosen(_:)))
      entry.representedObject = device.uniqueID
      entry.state = device.uniqueID == selected ? .on : .off
      menu.addItem(entry)
    }
    return menu
  }

  /// Same discovery as the `record` plugin, so ids match its `InputDevice.id`.
  static func inputDevices() -> [AVCaptureDevice] {
    var types: [AVCaptureDevice.DeviceType] = [.builtInMicrophone, .externalUnknown]
    if #available(macOS 14.0, *) { types.append(.microphone) }
    return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .audio, position: .unspecified).devices
  }

  @objc private func microphoneChosen(_ sender: NSMenuItem) {
    let id = sender.representedObject as? String ?? ""
    let label = Self.inputDevices().first { $0.uniqueID == id }?.localizedName ?? ""
    menuState["selectedMicrophone"] = id
    channel.invokeMethod("selectMicrophone", arguments: ["id": id, "label": label])
  }

  private func item(_ title: String, _ action: Selector) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    return item
  }

  private func disabled(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  // MARK: Window

  @objc private func toggleWindow() {
    if window?.isVisible == true && NSApp.isActive {
      hideWindow()
    } else {
      showWindow()
    }
  }

  @objc private func openSettings() {
    showWindow()
    channel.invokeMethod("openSettings", arguments: nil)
  }

  @objc private func quit() {
    NSApp.terminate(nil)
  }

  func showWindow() {
    hint.close()
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    if window?.isMiniaturized == true { window?.deminiaturize(nil) }
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func hideWindow() {
    window?.orderOut(nil)
    applyDockPolicy()
  }

  /// The close and minimise buttons both land here.
  func hideToTray() {
    hideWindow()
    channel.invokeMethod("hiddenToTray", arguments: nil)
  }

  private func applyDockPolicy() {
    let policy: NSApplication.ActivationPolicy = autoHideDockIcon ? .accessory : .regular
    if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
  }

  /// The close button hides to the tray (macOS always does).
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    hideToTray()
    return false
  }
}

// MARK: - Tray hint

struct TrayHintTexts {
  let title, description, settingsHint, openSettings, dismiss: String

  init(_ args: [String: Any]) {
    title = args["title"] as? String ?? ""
    description = args["description"] as? String ?? ""
    settingsHint = args["settingsHint"] as? String ?? ""
    openSettings = args["openSettings"] as? String ?? ""
    dismiss = args["dismiss"] as? String ?? ""
  }
}

/// The one-time "still running in the menu bar" bubble (300 pt wide, arrow at
/// the tray icon, closes after 8 s).
final class TrayHintPopover: NSObject {
  static let width: CGFloat = 300
  static let autoClose: TimeInterval = 8

  private let onOpenSettings: () -> Void
  private var popover: NSPopover?
  private var timer: Timer?

  init(onOpenSettings: @escaping () -> Void) {
    self.onOpenSettings = onOpenSettings
  }

  func show(_ texts: TrayHintTexts, from button: NSView) {
    close()
    let popover = NSPopover()
    popover.behavior = .applicationDefined
    popover.animates = true
    let controller = NSViewController()
    controller.view = content(texts)
    popover.contentViewController = controller
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    self.popover = popover
    timer = Timer.scheduledTimer(withTimeInterval: Self.autoClose, repeats: false) { [weak self] _ in
      self?.close()
    }
  }

  func close() {
    timer?.invalidate()
    timer = nil
    popover?.performClose(nil)
    popover = nil
  }

  private func content(_ t: TrayHintTexts) -> NSView {
    func label(_ s: String, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
      let f = NSTextField(wrappingLabelWithString: s)
      f.font = font
      f.textColor = color
      f.preferredMaxLayoutWidth = Self.width - 32
      return f
    }
    let settings = NSButton(title: t.openSettings, target: self, action: #selector(settingsClicked))
    let dismiss = NSButton(title: t.dismiss, target: self, action: #selector(dismissClicked))
    dismiss.keyEquivalent = "\r"
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let buttons = NSStackView(views: [spacer, settings, dismiss])
    buttons.orientation = .horizontal
    let stack = NSStackView(views: [
      label(t.title, font: .boldSystemFont(ofSize: 13)),
      label(t.description, font: .systemFont(ofSize: 12)),
      label(t.settingsHint, font: .systemFont(ofSize: 11), color: .secondaryLabelColor),
      buttons,
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 8
    stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 14, right: 16)
    stack.translatesAutoresizingMaskIntoConstraints = false
    buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
    stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    return stack
  }

  @objc private func settingsClicked() {
    close()
    onOpenSettings()
  }

  @objc private func dismissClicked() {
    close()
  }
}
