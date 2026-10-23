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
  private(set) var tray: TrayController?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Below this the sidebar plus the clipboard page's list/detail split no
    // longer fit (the detail's actions overflowed at the old 800x600).
    self.contentMinSize = NSSize(width: 960, height: 640)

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
