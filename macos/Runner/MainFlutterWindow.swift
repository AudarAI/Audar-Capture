import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var permissions: PermissionsChannel?
  private var permissionHelper: PermissionHelperChannel?
  private var hotkeys: HotkeyChannel?
  private var insertion: TextInsertionChannel?
  private var floatBar: FloatBarChannel?
  private var meetingDetect: MeetingDetectChannel?
  private var subtitles: SubtitleChannel?
  private var clipboard: ClipboardChannel?
  private var clipboardPanel: ClipboardPanelChannel?
  private var screenCapture: ScreenCaptureChannel?
  private var systemAudio: SystemAudioChannel?
  private var mics: [MicChannel] = []
  private var player: AudioPlayerChannel?
  private var chrome: WindowChromeChannel?
  private(set) var tray: TrayController?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Below this the sidebar plus the clipboard page's list/detail split no
    // longer fit (the detail's actions overflowed at the old 800x600).
    self.contentMinSize = NSSize(width: 960, height: 640)
    // A seamless title bar: no title, tinted like the app's sidebar (the
    // colour follows the theme through WindowChromeChannel). The bar stays
    // native, so dragging, double-click zoom and the traffic lights work as
    // in any Mac app.
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden

    RegisterGeneratedPlugins(registry: flutterViewController)
    let messenger = flutterViewController.engine.binaryMessenger
    permissions = PermissionsChannel(messenger: messenger)
    permissionHelper = PermissionHelperChannel(messenger: messenger)
    hotkeys = HotkeyChannel(messenger: messenger)
    insertion = TextInsertionChannel(messenger: messenger)
    floatBar = FloatBarChannel(messenger: messenger, mainWindow: self)
    tray = TrayController(window: self, messenger: messenger)
    meetingDetect = MeetingDetectChannel(messenger: messenger) { [weak self] in
      guard let self else { return }
      if let tray = self.tray {
        tray.showWindow()
      } else {
        self.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
      }
    }
    subtitles = SubtitleChannel(
      messenger: messenger,
      showMainWindow: { [weak self] in
        guard let self else { return }
        if let tray = self.tray {
          tray.showWindow()
        } else {
          self.makeKeyAndOrderFront(nil)
          NSApp.activate(ignoringOtherApps: true)
        }
      },
      hideMainWindow: { [weak self] in
        guard let self else { return }
        if let tray = self.tray {
          tray.hideToTray()
        } else {
          self.orderOut(nil)
        }
      })

    clipboard = ClipboardChannel(messenger: messenger)
    screenCapture = ScreenCaptureChannel(messenger: messenger)
    systemAudio = SystemAudioChannel(messenger: messenger)
    mics = [
      MicChannel(messenger: messenger, name: "audar/meeting-mic/pcm", voiceProcessing: true),
      MicChannel(messenger: messenger, name: "audar/dictation-mic/pcm", voiceProcessing: false),
      MicChannel(messenger: messenger, name: "audar/translate-mic/pcm", voiceProcessing: false),
    ]
    player = AudioPlayerChannel(messenger: messenger)
    chrome = WindowChromeChannel(messenger: messenger, window: self)
    clipboardPanel = ClipboardPanelChannel(messenger: messenger) { [weak self] in
      guard let self else { return }
      if let tray = self.tray {
        tray.showWindow()
      } else {
        self.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
      }
    }

    super.awakeFromNib()
  }

  /// The minimise button (and Cmd+M) hides to the tray instead of the Dock.
  override func performMiniaturize(_ sender: Any?) {
    guard let tray else { return super.performMiniaturize(sender) }
    tray.hideToTray()
  }

  override func miniaturize(_ sender: Any?) {
    guard let tray else { return super.miniaturize(sender) }
    tray.hideToTray()
  }
}

/// `audar/window`: keeps the native title bar in step with the app theme.
/// `setChrome {mode: "light"|"dark"|"system", color: 0xAARRGGBB}`.
final class WindowChromeChannel {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    channel = FlutterMethodChannel(name: "audar/window", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak window] call, result in
      guard let window else { return result(nil) }
      switch call.method {
      case "setChrome":
        let args = call.arguments as? [String: Any] ?? [:]
        switch args["mode"] as? String {
        case "dark": window.appearance = NSAppearance(named: .darkAqua)
        case "light": window.appearance = NSAppearance(named: .aqua)
        default: window.appearance = nil
        }
        if let argb = (args["color"] as? NSNumber)?.uint32Value {
          window.backgroundColor = NSColor(
            srgbRed: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
