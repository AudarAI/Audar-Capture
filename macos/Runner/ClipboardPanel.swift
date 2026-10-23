import ApplicationServices
import Cocoa
import FlutterMacOS

/// `speakly/clipboard/panel`: the original's bottom-docked clipboard history
/// panel (`ClipboardPanelWindow` + `renderer/clipboard-panel`) —
/// `NativeClipboardPanel` in lib/platform/clipboard_native.dart.
///
/// A full-width strip (8 pt inset, 260 pt tall) at the bottom of the screen
/// under the pointer, on every Space, that never activates Speakly but takes
/// the keyboard while shown. Before it appears it remembers the frontmost
/// app; a paste writes the clip (Dart), then `pasteToTarget` hides the
/// panel, brings that app back and posts Cmd+V. Clicking elsewhere hides it
/// (after a 350 ms grace).
///
/// Dart → native: `show {clips, query, filter, footer, canClear, texts,
/// focus}`, `update {…}`, `hide`, `toast {text}`, `pasteToTarget →
/// {success}`. Clips are `{id, type, typeLabel, text, files, image, pinned,
/// meta}` in display order.
/// Native → Dart: `query {query}`, `filter {filter}`, `paste|pastePlain|
/// copy|pin|delete|open|reveal {id}`, `clearHistory`, `openApp`, `hover`,
/// `hidden`.
///
/// Keys: ←/→ select, Return pastes, 1–9 paste that card, ⌘C copies, ⌘P pins,
/// ⌘O opens a file clip's files,
/// ⌫ deletes, Tab or typing goes to the search field, Esc clears the search
/// and then closes, ⌘W closes.
final class ClipboardPanelChannel {
  private let channel: FlutterMethodChannel
  private let showMainWindow: () -> Void
  private lazy var panel: ClipboardHistoryPanel = ClipboardHistoryPanel { [weak self] method, args in
    self?.event(method, args)
  }
  private var target: NSRunningApplication?

  init(messenger: FlutterBinaryMessenger, showMainWindow: @escaping () -> Void) {
    self.showMainWindow = showMainWindow
    channel = FlutterMethodChannel(name: "speakly/clipboard/panel", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func event(_ method: String, _ args: [String: Any]?) {
    if method == "openApp" {
      panel.dismiss(notify: false)
      showMainWindow()
    }
    channel.invokeMethod(method, arguments: args)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "show":
      if !panel.isVisible {
        // Sampled before the panel takes the keyboard, so the paste goes
        // back where the user was.
        target = NSWorkspace.shared.frontmostApplication
      }
      panel.render(args, resetSelection: !panel.isVisible)
      panel.present(focus: args["focus"] as? Bool ?? true)
      result(nil)
    case "update":
      if panel.isVisible { panel.render(args, resetSelection: false) }
      result(nil)
    case "hide":
      panel.dismiss(notify: false)
      result(nil)
    case "toast":
      panel.toast(args["text"] as? String ?? "")
      result(nil)
    case "pasteToTarget":
      pasteToTarget(result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Hide → activate the remembered app → 300 ms → Cmd+V (original
  /// `ClipboardPaster._dispatchKeystroke`). Without Accessibility the
  /// keystroke cannot be posted, so the panel stays up and Dart says so.
  private func pasteToTarget(_ result: @escaping FlutterResult) {
    guard AXIsProcessTrusted() else {
      NSLog("[ClipboardPanel] paste refused: Accessibility not granted")
      result(["success": false])
      return
    }
    let app = target
    if let app, app.isTerminated {
      // A blind Cmd+V would land wherever focus is now; the clip stays on
      // the clipboard for a manual paste.
      panel.dismiss(notify: true)
      result(["success": false])
      return
    }
    panel.dismiss(notify: true)
    if let app {
      if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
        NSApp.activate(ignoringOtherApps: true)
      } else {
        app.activate(options: [])
      }
    }
    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.3) {
      SimulatedInput.key(TextInsertionChannel.keyCommand, down: true, flags: .maskCommand)
      usleep(10_000)
      SimulatedInput.key(TextInsertionChannel.keyV, down: true, flags: .maskCommand)
      SimulatedInput.key(TextInsertionChannel.keyV, down: false, flags: .maskCommand)
      SimulatedInput.key(TextInsertionChannel.keyCommand, down: false)
      NSLog("[ClipboardPanel] pasted into %@", app?.bundleIdentifier ?? "?")
      DispatchQueue.main.async { result(["success": true]) }
    }
  }
}

private final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

/// Reports the pointer entering (a show-on-copy panel then stays).
private final class HoverView: NSView {
  var onEnter: () -> Void = {}
  override var isFlipped: Bool { true }
  // Holds the keyboard when the search field does not.
  override var acceptsFirstResponder: Bool { true }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  override func mouseEntered(with event: NSEvent) { onEnter() }
}

struct PanelClip {
  let id: Int
  let type: String
  let typeLabel: String
  let text: String
  let files: [String]
  let image: String?
  let pinned: Bool
  let meta: String

  init(_ m: [String: Any]) {
    id = (m["id"] as? NSNumber)?.intValue ?? 0
    type = m["type"] as? String ?? "text"
    typeLabel = m["typeLabel"] as? String ?? ""
    text = m["text"] as? String ?? ""
    files = m["files"] as? [String] ?? []
    image = m["image"] as? String
    pinned = m["pinned"] as? Bool ?? false
    meta = m["meta"] as? String ?? ""
  }
}

final class ClipboardHistoryPanel: NSPanel, NSWindowDelegate, NSSearchFieldDelegate {
  static let height: CGFloat = 260
  static let inset: CGFloat = 8
  static let cardWidth: CGFloat = 240
  static let gap: CGFloat = 12
  static let filters = ["text", "html", "image", "file", "pinned"]

  private var send: (String, [String: Any]?) -> Void = { _, _ in }
  private let root = HoverView()
  private let search = NSSearchField()
  private var filterButtons: [NSButton] = []
  private let openButton = NSButton()
  private let scroll = NSScrollView()
  private let track = FlippedView()
  private let emptyLabel = NSTextField(labelWithString: "")
  private let footerLabel = NSTextField(labelWithString: "")
  private let clearButton = NSButton()
  private let toastLabel = NSTextField(labelWithString: "")

  private var clips: [PanelClip] = []
  private var cards: [ClipCardView] = []
  private var texts: [String: String] = [:]
  private var filter: String?
  private var selected = 0
  private var selectedId: Int?
  private var shownAt = Date.distantPast
  private var menuOpen = false
  private var dismissing = false
  private var confirmingClear = false
  private var keyMonitor: Any?
  private var searchTimer: Timer?
  private var toastTimer: Timer?
  private var clearTimer: Timer?
  private var images: [String: NSImage] = [:]
  private var lastQuery = ""

  convenience init(send: @escaping (String, [String: Any]?) -> Void) {
    self.init(
      contentRect: NSRect(x: 0, y: 0, width: 900, height: Self.height),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    self.send = send
    isFloatingPanel = true
    level = .statusBar
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    delegate = self
    build()
  }

  // Takes the keyboard without activating Speakly.
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  private func build() {
    root.frame = NSRect(x: 0, y: 0, width: 900, height: Self.height)
    root.autoresizingMask = [.width, .height]
    root.onEnter = { [weak self] in self?.send("hover", nil) }
    contentView = root

    let effect = NSVisualEffectView(frame: root.bounds)
    effect.autoresizingMask = [.width, .height]
    effect.material = .popover
    effect.blendingMode = .behindWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.cornerRadius = 14
    effect.layer?.masksToBounds = true
    root.addSubview(effect)

    let mark = NSImageView(frame: NSRect(x: 14, y: 14, width: 18, height: 18))
    mark.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: nil)
    mark.contentTintColor = .secondaryLabelColor
    root.addSubview(mark)

    search.frame = NSRect(x: 40, y: 10, width: 300, height: 26)
    search.delegate = self
    search.focusRingType = .none
    search.sendsSearchStringImmediately = true
    root.addSubview(search)

    var x: CGFloat = 352
    for f in Self.filters {
      let b = NSButton(title: f, target: self, action: #selector(filterClicked(_:)))
      b.bezelStyle = .recessed
      b.setButtonType(.pushOnPushOff)
      b.identifier = NSUserInterfaceItemIdentifier(f)
      b.controlSize = .small
      b.frame = NSRect(x: x, y: 12, width: 64, height: 22)
      root.addSubview(b)
      filterButtons.append(b)
      x += 68
    }

    openButton.isBordered = false
    openButton.bezelStyle = .regularSquare
    openButton.image = NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: nil)
    openButton.imagePosition = .imageOnly
    openButton.contentTintColor = .secondaryLabelColor
    openButton.target = self
    openButton.action = #selector(openClicked)
    openButton.frame = NSRect(x: root.bounds.width - 38, y: 11, width: 24, height: 24)
    openButton.autoresizingMask = [.minXMargin]
    root.addSubview(openButton)

    scroll.frame = NSRect(x: 0, y: 44, width: root.bounds.width, height: Self.height - 44 - 30)
    scroll.autoresizingMask = [.width]
    scroll.drawsBackground = false
    scroll.hasHorizontalScroller = true
    scroll.hasVerticalScroller = false
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    scroll.horizontalScrollElasticity = .allowed
    scroll.verticalScrollElasticity = .none
    track.frame = NSRect(x: 0, y: 0, width: root.bounds.width, height: scroll.frame.height)
    scroll.documentView = track
    root.addSubview(scroll)

    emptyLabel.alignment = .center
    emptyLabel.textColor = .secondaryLabelColor
    emptyLabel.font = .systemFont(ofSize: 13)
    emptyLabel.maximumNumberOfLines = 2
    emptyLabel.frame = NSRect(x: 0, y: 44 + (scroll.frame.height - 40) / 2, width: root.bounds.width, height: 40)
    emptyLabel.autoresizingMask = [.width]
    root.addSubview(emptyLabel)

    footerLabel.font = .systemFont(ofSize: 11)
    footerLabel.textColor = .secondaryLabelColor
    footerLabel.frame = NSRect(x: 16, y: Self.height - 24, width: 300, height: 16)
    root.addSubview(footerLabel)

    toastLabel.font = .systemFont(ofSize: 12, weight: .medium)
    toastLabel.alignment = .center
    toastLabel.frame = NSRect(x: 0, y: Self.height - 25, width: root.bounds.width, height: 18)
    toastLabel.autoresizingMask = [.width]
    toastLabel.isHidden = true
    root.addSubview(toastLabel)

    clearButton.isBordered = false
    clearButton.bezelStyle = .regularSquare
    clearButton.font = .systemFont(ofSize: 11)
    clearButton.contentTintColor = .secondaryLabelColor
    clearButton.alignment = .right
    clearButton.target = self
    clearButton.action = #selector(clearClicked)
    clearButton.frame = NSRect(x: root.bounds.width - 216, y: Self.height - 25, width: 200, height: 18)
    clearButton.autoresizingMask = [.minXMargin]
    root.addSubview(clearButton)
  }

  // MARK: placement & visibility

  func present(focus: Bool) {
    let wasVisible = isVisible
    if !wasVisible {
      let mouse = NSEvent.mouseLocation
      let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
      if let area = screen?.visibleFrame {
        let width = max(320, area.width - 2 * Self.inset)
        setFrame(NSRect(x: area.minX + Self.inset, y: area.minY + Self.inset, width: width, height: Self.height), display: false)
      }
      layoutCards()
      shownAt = Date()
    }
    if focus {
      makeKeyAndOrderFront(nil)
      makeFirstResponder(root)
      installKeyMonitor()
    } else {
      orderFrontRegardless()
    }
    if !wasVisible { scroll.contentView.scroll(to: .zero) }
  }

  /// Hides; [notify] tells Dart (closures it did not ask for).
  func dismiss(notify: Bool) {
    guard isVisible, !dismissing else { return }
    dismissing = true
    defer { dismissing = false }
    orderOut(nil)
    removeKeyMonitor()
    searchTimer?.invalidate()
    search.stringValue = ""
    lastQuery = ""
    confirmingClear = false
    if notify { send("hidden", nil) }
  }

  func windowDidResignKey(_ notification: Notification) {
    // A context menu takes key for a moment; so does the grace right after
    // showing while focus settles.
    if menuOpen || Date().timeIntervalSince(shownAt) < 0.35 { return }
    dismiss(notify: true)
  }

  // MARK: content

  func render(_ args: [String: Any], resetSelection: Bool) {
    texts = args["texts"] as? [String: String] ?? texts
    clips = (args["clips"] as? [[String: Any]] ?? []).map(PanelClip.init)
    filter = args["filter"] as? String
    let query = args["query"] as? String ?? ""
    if resetSelection {
      search.stringValue = query
      lastQuery = query
    }
    search.placeholderString = texts["search"]
    for b in filterButtons {
      let f = b.identifier?.rawValue ?? ""
      b.title = texts["filter.\(f)"] ?? f
      b.state = filter == f ? .on : .off
    }
    openButton.toolTip = texts["openApp"]
    footerLabel.stringValue = clips.isEmpty ? "" : args["footer"] as? String ?? ""
    let canClear = args["canClear"] as? Bool ?? false
    clearButton.isHidden = clips.isEmpty || !canClear
    updateClearTitle()

    // Selection follows its clip; a new search or filter starts at the first.
    if resetSelection || selectedId == nil {
      selected = 0
    } else if let idx = clips.firstIndex(where: { $0.id == selectedId }) {
      selected = idx
    } else {
      selected = min(selected, max(0, clips.count - 1))
    }
    selectedId = clips.indices.contains(selected) ? clips[selected].id : nil

    let filtered = !query.isEmpty || filter != nil
    if clips.isEmpty {
      let hint = texts["openHint"] ?? ""
      emptyLabel.stringValue = filtered ? (texts["noMatch"] ?? "") : [texts["noClips"] ?? "", hint].filter { !$0.isEmpty }.joined(separator: "\n")
    }
    emptyLabel.isHidden = !clips.isEmpty
    let keep = Set(clips.compactMap { $0.image })
    images = images.filter { keep.contains($0.key) }
    rebuildCards()
    if resetSelection { scroll.contentView.scroll(to: .zero) }
  }

  private func rebuildCards() {
    cards.forEach { $0.removeFromSuperview() }
    cards = clips.enumerated().map { (i, clip) -> ClipCardView in
      let card = ClipCardView(clip: clip, number: i < 9 ? i + 1 : nil, image: image(clip.image))
      card.onClick = { [weak self] in self?.select(i) }
      card.onDoubleClick = { [weak self] in self?.send("paste", ["id": clip.id]) }
      card.onMenu = { [weak self] event, view in self?.showMenu(for: clip, event: event, in: view) }
      track.addSubview(card)
      return card
    }
    layoutCards()
    updateSelection(scroll: false)
  }

  private func image(_ path: String?) -> NSImage? {
    guard let path else { return nil }
    if let cached = images[path] { return cached }
    let img = NSImage(contentsOfFile: path)
    images[path] = img
    return img
  }

  private func layoutCards() {
    let h = scroll.frame.height - 10
    for (i, card) in cards.enumerated() {
      card.frame = NSRect(x: 12 + CGFloat(i) * (Self.cardWidth + Self.gap), y: 2, width: Self.cardWidth, height: h)
    }
    let width = 12 + CGFloat(cards.count) * (Self.cardWidth + Self.gap)
    track.frame = NSRect(x: 0, y: 0, width: max(width, scroll.contentSize.width), height: scroll.frame.height)
  }

  private func select(_ i: Int) {
    guard clips.indices.contains(i) else { return }
    selected = i
    selectedId = clips[i].id
    if !isKeyWindow {
      makeKeyAndOrderFront(nil)
      installKeyMonitor()
    }
    makeFirstResponder(root)
    updateSelection(scroll: true)
  }

  private func updateSelection(scroll doScroll: Bool) {
    for (i, card) in cards.enumerated() { card.isSelected = i == selected }
    if doScroll, cards.indices.contains(selected) {
      track.scrollToVisible(cards[selected].frame.insetBy(dx: -12, dy: 0))
    }
  }

  func toast(_ text: String) {
    toastTimer?.invalidate()
    toastLabel.stringValue = text
    toastLabel.isHidden = text.isEmpty
    toastTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
      self?.toastLabel.isHidden = true
    }
  }

  // MARK: actions

  @objc private func filterClicked(_ sender: NSButton) {
    let f = sender.identifier?.rawValue
    let next: String? = filter == f ? nil : f
    selectedId = nil
    send("filter", ["filter": next.map { $0 as Any } ?? NSNull()])
  }

  @objc private func openClicked() { send("openApp", nil) }

  /// Two-step: the first click asks, a second within 3 s clears.
  @objc private func clearClicked() {
    clearTimer?.invalidate()
    if confirmingClear {
      confirmingClear = false
      updateClearTitle()
      send("clearHistory", nil)
      return
    }
    confirmingClear = true
    updateClearTitle()
    clearTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
      self?.confirmingClear = false
      self?.updateClearTitle()
    }
  }

  private func updateClearTitle() {
    let title = confirmingClear ? texts["confirmClear"] ?? "" : texts["clearAll"] ?? ""
    clearButton.attributedTitle = NSAttributedString(string: title, attributes: [
      .font: NSFont.systemFont(ofSize: 11, weight: confirmingClear ? .semibold : .regular),
      .foregroundColor: confirmingClear ? NSColor.systemRed : NSColor.secondaryLabelColor,
    ])
  }

  private func showMenu(for clip: PanelClip, event: NSEvent, in view: NSView) {
    let menu = NSMenu()
    func add(_ key: String, _ action: String, enabled: Bool = true) {
      let item = NSMenuItem(title: texts[key] ?? key, action: #selector(menuAction(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = [action, clip.id] as [Any]
      item.isEnabled = enabled
      menu.addItem(item)
    }
    menu.autoenablesItems = false
    if clip.type == "file_path" {
      add("open", "open")
      add("reveal", "reveal")
      menu.addItem(.separator())
    }
    add("paste", "paste")
    add("pastePlain", "pastePlain", enabled: !clip.text.isEmpty)
    add("copy", "copy")
    menu.addItem(.separator())
    add(clip.pinned ? "unpin" : "pin", "pin")
    menu.addItem(.separator())
    add("delete", "delete")
    menuOpen = true
    NSMenu.popUpContextMenu(menu, with: event, for: view)
    menuOpen = false
  }

  @objc private func menuAction(_ item: NSMenuItem) {
    guard let pair = item.representedObject as? [Any], let action = pair.first as? String, let id = pair.last as? Int
    else { return }
    send(action, ["id": id])
  }

  // MARK: search

  func controlTextDidChange(_ obj: Notification) {
    searchTimer?.invalidate()
    searchTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in
      guard let self else { return }
      let q = self.search.stringValue
      guard q != self.lastQuery else { return }
      self.lastQuery = q
      self.selectedId = nil
      self.send("query", ["query": q])
    }
  }

  private var isEditingSearch: Bool { firstResponder === search.currentEditor() }

  // MARK: keyboard

  private func installKeyMonitor() {
    guard keyMonitor == nil else { return }
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, event.window === self else { return event }
      return self.handleKey(event) ? nil : event
    }
  }

  private func removeKeyMonitor() {
    if let m = keyMonitor { NSEvent.removeMonitor(m) }
    keyMonitor = nil
  }

  /// True when consumed.
  private func handleKey(_ e: NSEvent) -> Bool {
    let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
    let cmd = mods.contains(.command)
    let chars = e.charactersIgnoringModifiers ?? ""
    let current = clips.indices.contains(selected) ? clips[selected] : nil

    switch e.keyCode {
    case 53: // Esc: leave the search, then clear it, then close
      if !search.stringValue.isEmpty {
        search.stringValue = ""
        controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        makeFirstResponder(root)
      } else if isEditingSearch {
        makeFirstResponder(root)
      } else {
        dismiss(notify: true)
      }
      return true
    case 36, 76: // Return
      if let current { send(mods.contains(.shift) && cmd ? "pastePlain" : "paste", ["id": current.id]) }
      return true
    case 48: // Tab
      makeFirstResponder(isEditingSearch ? root : search)
      return true
    default:
      break
    }
    if cmd && chars == "w" {
      dismiss(notify: true)
      return true
    }
    if isEditingSearch {
      // Arrows leave the field only when it is empty; typing stays there.
      if (e.keyCode == 123 || e.keyCode == 124 || e.keyCode == 125) && search.stringValue.isEmpty {
        makeFirstResponder(root)
        return true
      }
      return false
    }
    switch e.keyCode {
    case 123: // ←
      if selected > 0 { selected -= 1; selectedId = clips[selected].id; updateSelection(scroll: true) }
      return true
    case 124: // →
      if selected + 1 < clips.count { selected += 1; selectedId = clips[selected].id; updateSelection(scroll: true) }
      return true
    case 115: // Home
      if !clips.isEmpty { selected = 0; selectedId = clips[0].id; updateSelection(scroll: true) }
      return true
    case 119: // End
      if !clips.isEmpty { selected = clips.count - 1; selectedId = clips[selected].id; updateSelection(scroll: true) }
      return true
    case 51, 117: // ⌫ / ⌦
      if let current { send("delete", ["id": current.id]) }
      return true
    default:
      break
    }
    if cmd && chars == "c" {
      if let current { send("copy", ["id": current.id]) }
      return true
    }
    if cmd && chars == "o" {
      if let current, current.type == "file_path" { send("open", ["id": current.id]) }
      return true
    }
    if cmd && chars == "p" {
      if let current { send("pin", ["id": current.id]) }
      return true
    }
    if cmd && mods.contains(.shift) && chars.lowercased() == "v" {
      if let current { send("pastePlain", ["id": current.id]) }
      return true
    }
    if cmd || mods.contains(.control) || mods.contains(.option) { return false }
    if let d = Int(chars), (1...9).contains(d) {
      if d - 1 < clips.count { send("paste", ["id": clips[d - 1].id]) }
      return true
    }
    // Any other printable key starts a search.
    if let scalar = chars.unicodeScalars.first, !CharacterSet.controlCharacters.contains(scalar),
      e.keyCode < 96 || e.keyCode > 126
    {
      makeFirstResponder(search)
      search.currentEditor()?.insertText(e.characters ?? chars)
      return true
    }
    return false
  }
}

/// One card: number, type badge, pin, "source · age · uses", then the text,
/// the image or the file names.
final class ClipCardView: NSView {
  var onClick: () -> Void = {}
  var onDoubleClick: () -> Void = {}
  var onMenu: (NSEvent, NSView) -> Void = { _, _ in }
  var isSelected = false {
    didSet { updateLook() }
  }

  private let clip: PanelClip
  private let header = NSTextField(labelWithString: "")
  private let meta = NSTextField(labelWithString: "")
  private let body = NSTextField(wrappingLabelWithString: "")
  private let imageView = NSImageView()

  override var isFlipped: Bool { true }

  init(clip: PanelClip, number: Int?, image: NSImage?) {
    self.clip = clip
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = 10
    layer?.borderWidth = 1

    let badge = [number.map(String.init), clip.typeLabel.uppercased(), clip.pinned ? "📌" : nil]
      .compactMap { $0 }.joined(separator: "  ")
    header.stringValue = badge
    header.font = .systemFont(ofSize: 10, weight: .semibold)
    header.textColor = .secondaryLabelColor
    addSubview(header)

    meta.stringValue = clip.meta
    meta.font = .systemFont(ofSize: 10)
    meta.textColor = .tertiaryLabelColor
    meta.alignment = .right
    meta.lineBreakMode = .byTruncatingHead
    addSubview(meta)

    if let image, clip.type == "image" {
      imageView.image = image
      imageView.imageScaling = .scaleProportionallyUpOrDown
      imageView.wantsLayer = true
      imageView.layer?.cornerRadius = 6
      imageView.layer?.masksToBounds = true
      addSubview(imageView)
    } else {
      body.maximumNumberOfLines = 0
      body.lineBreakMode = .byWordWrapping
      body.cell?.truncatesLastVisibleLine = true
      body.textColor = .labelColor
      if !clip.files.isEmpty {
        body.stringValue = clip.files.map { "📄 " + $0 }.joined(separator: "\n")
        body.font = .systemFont(ofSize: 12)
      } else if clip.type == "text" || clip.type == "json" {
        body.stringValue = clip.text
        body.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
      } else {
        body.stringValue = clip.text
        body.font = .systemFont(ofSize: 12)
      }
      addSubview(body)
    }
    updateLook()
  }

  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    header.frame = NSRect(x: 10, y: 8, width: bounds.width * 0.45, height: 14)
    meta.frame = NSRect(x: bounds.width * 0.45 + 10, y: 8, width: bounds.width * 0.55 - 20, height: 14)
    let content = NSRect(x: 10, y: 28, width: bounds.width - 20, height: bounds.height - 36)
    imageView.frame = content
    body.frame = content
  }

  private func updateLook() {
    layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.85).cgColor
    layer?.borderColor = (isSelected ? NSColor.controlAccentColor : NSColor.separatorColor).cgColor
    layer?.borderWidth = isSelected ? 2 : 1
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      onMenu(event, self)
      return
    }
    if event.clickCount >= 2 {
      onDoubleClick()
    } else {
      onClick()
    }
  }

  override func rightMouseDown(with event: NSEvent) {
    onClick()
    onMenu(event, self)
  }
}
