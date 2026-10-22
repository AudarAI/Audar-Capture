import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var permissions: PermissionsChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    permissions = PermissionsChannel(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
