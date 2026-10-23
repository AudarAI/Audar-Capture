import ApplicationServices
import Cocoa
import FlutterMacOS

/// Synthetic input shared by the inserter and the hotkey tap: every event we
/// post comes from this private source, and the tap passes events carrying its
/// state id straight through (original "PASSING THROUGH" check).
enum SimulatedInput {
  static let source = CGEventSource(stateID: .privateState)
  static var stateID: Int64 { Int64(source?.sourceStateID.rawValue ?? 0) }

  static func isOwn(_ event: CGEvent) -> Bool {
    source != nil && event.getIntegerValueField(.eventSourceStateID) == stateID
  }

  static func key(_ code: CGKeyCode, down: Bool, flags: CGEventFlags = []) {
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
    event.flags = flags
    event.post(tap: .cghidEventTap)
  }
}

/// `speakly/native` `insertText {text}` for `NativeBridge` in
/// lib/platform/platform_services.dart: the original helper's clipboard paste
/// path (evidence 04 §2.5). Save every pasteboard type, set the string,
/// Cmd↓ · 10 ms · V↓ V↑ · Cmd↑, wait 200 ms, restore.
///
/// Replies `{success}` or `{success:false, data:{errorCode, reason}}`. It
/// refuses while Speakly itself is frontmost (there is no other app to type
/// into) so the Dart side shows the result card instead.
final class TextInsertionChannel {
  static let keyV: CGKeyCode = 9
  static let keyCommand: CGKeyCode = 55

  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "speakly.insert")

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/native", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "insertText" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let text = (call.arguments as? [String: Any])?["text"] as? String ?? ""
    if text.isEmpty {
      result(["success": true])
      return
    }
    guard AXIsProcessTrusted() else {
      result(Self.failure(-1, "Accessibility permission not granted"))
      return
    }
    if NSApp.isActive {
      result(Self.failure(-2, "Speakly is frontmost"))
      return
    }
    let target = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
    queue.async {
      let ok = Self.paste(text)
      NSLog("[Insert] pasted %d chars into %@: %@", text.utf16.count, target, ok ? "ok" : "failed")
      DispatchQueue.main.async {
        result(ok ? ["success": true] : Self.failure(-1, "pasteboard write failed"))
      }
    }
  }

  private static func failure(_ code: Int, _ reason: String) -> [String: Any] {
    ["success": false, "data": ["errorCode": code, "reason": reason]]
  }

  /// Runs off the main thread; NSPasteboard is thread-safe for this use.
  private static func paste(_ text: String) -> Bool {
    let board = NSPasteboard.general
    let saved = save(board)
    board.clearContents()
    guard board.setString(text, forType: .string) else {
      restore(board, saved)
      return false
    }
    SimulatedInput.key(keyCommand, down: true, flags: .maskCommand)
    usleep(10_000)
    SimulatedInput.key(keyV, down: true, flags: .maskCommand)
    SimulatedInput.key(keyV, down: false, flags: .maskCommand)
    SimulatedInput.key(keyCommand, down: false)
    usleep(200_000)
    restore(board, saved)
    return true
  }

  private static func save(_ board: NSPasteboard) -> [(NSPasteboard.PasteboardType, Data)] {
    var out: [(NSPasteboard.PasteboardType, Data)] = []
    for item in board.pasteboardItems ?? [] {
      for type in item.types {
        if let data = item.data(forType: type) { out.append((type, data)) }
      }
    }
    return out
  }

  /// Like the original, every saved type goes back into one item, so
  /// multi-item clipboards come back merged.
  private static func restore(_ board: NSPasteboard, _ saved: [(NSPasteboard.PasteboardType, Data)]) {
    board.clearContents()
    guard !saved.isEmpty else { return }
    let item = NSPasteboardItem()
    for (type, data) in saved { item.setData(data, forType: type) }
    if !board.writeObjects([item]) { NSLog("[Insert] pasteboard restore failed") }
  }
}
