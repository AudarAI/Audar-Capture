import Cocoa
import FlutterMacOS

/// `speakly/clipboard`: the pasteboard side of the clipboard manager
/// (`NativeClipboardSource` in lib/platform/clipboard_native.dart), after
/// the original helper's `getClipboardChangeCount`,
/// `readClipboardMultiFormat`, `writeClipboardMultiFormat` and
/// `getActiveApplication`.
///
/// - `changeCount → {changeCount}`
/// - `read → {changeCount, kind, text?, html?, filePaths?, imagePng?,
///   formats: [{format, data}]}` where kind is `concealed` (password
///   managers' marker types), `file_path`, `html`, `text`, `image`,
///   `oversize` or `empty`. Classification order as in the original: marker
///   types, file URLs, then HTML and text — unless the copy is an image whose
///   text/HTML is blank (browsers' "Copy Image") — then the image (PNG, JPEG
///   size-checked, TIFF converted to PNG). `formats` holds every flavour of
///   the first item, each at most 32 MB and 64 MB in total.
/// - `frontmostApp → {name, bundleId, pid}`
/// - `writeText {text} → {success, changeCount}`
/// - `writeFormats {formats, filePaths} → {success, changeCount}`: file URLs
///   when `filePaths` is non-empty, otherwise one item with every format.
///
/// Reads run on their own queue: a promised flavour can take a while to
/// materialise. Clipboard content is never logged.
final class ClipboardChannel {
  static let maxRepresentationBytes = 32 * 1024 * 1024
  static let maxTotalBytes = 64 * 1024 * 1024
  static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
  static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
  static let jpegType = NSPasteboard.PasteboardType("public.jpeg")

  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "speakly.clipboard-io")

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/clipboard", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "changeCount":
      result(["changeCount": NSPasteboard.general.changeCount])
    case "read":
      queue.async {
        let out = Self.read(NSPasteboard.general)
        DispatchQueue.main.async { result(out) }
      }
    case "frontmostApp":
      let app = NSWorkspace.shared.frontmostApplication
      result([
        "name": app?.localizedName ?? "",
        "bundleId": app?.bundleIdentifier ?? "",
        "pid": Int(app?.processIdentifier ?? 0),
      ])
    case "writeText":
      let board = NSPasteboard.general
      board.clearContents()
      let ok = board.setString(args["text"] as? String ?? "", forType: .string)
      result(["success": ok, "changeCount": board.changeCount])
    case "writeFormats":
      let formats = (args["formats"] as? [[String: Any]] ?? []).compactMap { f -> (String, Data)? in
        guard let name = f["format"] as? String, let data = f["data"] as? FlutterStandardTypedData else { return nil }
        return (name, data.data)
      }
      let paths = args["filePaths"] as? [String] ?? []
      let ok = Self.write(NSPasteboard.general, formats: formats, filePaths: paths)
      result(["success": ok, "changeCount": NSPasteboard.general.changeCount])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  static func write(_ board: NSPasteboard, formats: [(String, Data)], filePaths: [String]) -> Bool {
    if !filePaths.isEmpty {
      board.clearContents()
      let urls = filePaths.map { NSURL(fileURLWithPath: $0) }
      let ok = board.writeObjects(urls)
      if !ok { NSLog("[Clipboard] writing %d file URLs failed", filePaths.count) }
      return ok
    }
    guard !formats.isEmpty else { return false }
    board.clearContents()
    let item = NSPasteboardItem()
    for (name, data) in formats {
      item.setData(data, forType: NSPasteboard.PasteboardType(name))
    }
    let ok = board.writeObjects([item])
    if !ok { NSLog("[Clipboard] writing %d formats failed", formats.count) }
    return ok
  }

  private static func isBlank(_ s: String?) -> Bool {
    s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
  }

  /// Rough tag strip, only to tell a blank `<img>` wrapper from real HTML.
  private static func htmlText(_ html: String) -> String {
    html.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
      .replacingOccurrences(of: "&nbsp;", with: " ")
  }

  static func read(_ board: NSPasteboard) -> [String: Any] {
    var out: [String: Any] = ["changeCount": board.changeCount]
    let types = board.types ?? []
    if types.isEmpty {
      out["kind"] = "empty"
      return out
    }
    if types.contains(concealedType) || types.contains(transientType) {
      out["kind"] = "concealed"
      return out
    }
    out["formats"] = representations(board)

    let fileURLs = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    if !fileURLs.isEmpty {
      out["kind"] = "file_path"
      out["filePaths"] = fileURLs.map { $0.path }
      return out
    }

    let text = board.string(forType: .string)
    let html = board.string(forType: .html)
    let hasImage = types.contains(.png) || types.contains(.tiff) || types.contains(jpegType)
    let imageOnly = hasImage && isBlank(text) && (html == nil || isBlank(htmlText(html!)))
    if !imageOnly {
      if let html, !html.isEmpty {
        out["kind"] = "html"
        out["html"] = html
        if let text { out["text"] = text }
        return out
      }
      if let text, !text.isEmpty {
        out["kind"] = "text"
        out["text"] = text
        return out
      }
    }

    for type in [NSPasteboard.PasteboardType.png, jpegType] {
      if let data = board.data(forType: type), !data.isEmpty, data.count > maxRepresentationBytes {
        out["kind"] = "oversize"
        return out
      }
    }
    var png = board.data(forType: .png)
    if png == nil || png!.isEmpty {
      for type in [jpegType, NSPasteboard.PasteboardType.tiff] {
        if let data = board.data(forType: type), !data.isEmpty, let rep = NSBitmapImageRep(data: data) {
          png = rep.representation(using: .png, properties: [:])
          if png != nil { break }
        }
      }
    }
    if let png, !png.isEmpty {
      out["kind"] = "image"
      out["imagePng"] = FlutterStandardTypedData(bytes: png)
      return out
    }
    out["kind"] = "empty"
    return out
  }

  /// Every flavour of the first item within the size budgets.
  private static func representations(_ board: NSPasteboard) -> [[String: Any]] {
    guard let item = board.pasteboardItems?.first else { return [] }
    var total = 0
    var out: [[String: Any]] = []
    for type in item.types {
      guard let data = item.data(forType: type), !data.isEmpty else { continue }
      if data.count > maxRepresentationBytes {
        NSLog("[Clipboard] skipping oversized flavour %@ (%d bytes)", type.rawValue, data.count)
        continue
      }
      if total + data.count > maxTotalBytes {
        NSLog("[Clipboard] flavour budget exceeded, skipping %@ (%d bytes)", type.rawValue, data.count)
        continue
      }
      total += data.count
      out.append(["format": type.rawValue, "data": FlutterStandardTypedData(bytes: data)])
    }
    return out
  }
}
