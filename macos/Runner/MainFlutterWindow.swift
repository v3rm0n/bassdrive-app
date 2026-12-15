import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    titlebarSeparatorStyle = .none
    appearance = NSAppearance(named: .darkAqua)
    self.contentViewController = flutterViewController
    contentMinSize = NSSize(width: 400, height: 560)
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let titleBar = FlutterEventChannel(
      name: "io.maido.bassdrive/titleBarInset",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    titleBar.setStreamHandler(TitleBarInset(window: self))

    super.awakeFromNib()
  }
}

// Flutter's macOS view metrics omit the area covered by the native title bar.
private final class TitleBarInset: NSObject, FlutterStreamHandler {
  private weak var window: NSWindow?
  private var observation: NSKeyValueObservation?

  init(window: NSWindow) {
    self.window = window
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError? {
    var previous: CGFloat?
    observation = window?.observe(\.contentLayoutRect, options: [.initial, .new]) { window, _ in
      let inset = max(0, window.frame.height - window.contentLayoutRect.maxY)
      if inset != previous {
        previous = inset
        events(Double(inset))
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    observation = nil
    return nil
  }
}
