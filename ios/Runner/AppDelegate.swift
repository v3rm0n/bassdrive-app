import Flutter
import UIKit
import AVFoundation
import CarPlay

@main
@objc class AppDelegate: FlutterAppDelegate {
  // A car scene can be connected before the phone has a window.
  let engine = FlutterEngine(name: "bassdrive", project: nil, allowHeadlessExecution: true)
  lazy var library = FlutterMethodChannel(name: "io.maido.bassdrive/car",
                                          binaryMessenger: engine.binaryMessenger)

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let audioSession = AVAudioSession.sharedInstance()
    do {
      try audioSession.setCategory(.playback, mode: .default, options: [.allowAirPlay])
      try audioSession.setActive(true)
    } catch {
      print("Failed to set up audio session")
    }
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

class PhoneSceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene,
          let app = UIApplication.shared.delegate as? AppDelegate else { return }
    let phone = UIWindow(windowScene: scene)
    phone.rootViewController = FlutterViewController(engine: app.engine, nibName: nil, bundle: nil)
    window = phone
    phone.makeKeyAndVisible()
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}

@available(iOS 14.0, *)
class CarSceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
  private weak var controller: CPInterfaceController?
  private var library: FlutterMethodChannel? {
    (UIApplication.shared.delegate as? AppDelegate)?.library
  }

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didConnect interfaceController: CPInterfaceController) {
    controller = interfaceController
    let root = CPListTemplate(title: "Bassdrive", sections: [])
    interfaceController.setRootTemplate(root, animated: false, completion: nil)
    populate(root, id: "root")
  }

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didDisconnectInterfaceController interfaceController: CPInterfaceController) {
    controller = nil
  }

  private func populate(_ list: CPListTemplate, id: String) {
    library?.invokeMethod("browse", arguments: id) { [weak self, weak list] result in
      guard let self, let list, self.controller != nil else { return }
      let rows = result as? [[String: Any]] ?? []
      var items = rows.compactMap { row -> CPListItem? in
        guard let key = row["id"] as? String, let title = row["title"] as? String else { return nil }
        let item = CPListItem(text: title, detailText: row["artist"] as? String)
        item.handler = { [weak self] _, done in
          guard let self, let controller = self.controller else { done(); return }
          if row["playable"] as? Bool == true {
            self.library?.invokeMethod("play", arguments: key) { success in
              if success as? Bool == true {
                controller.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
              } else {
                let alert = CPAlertTemplate(titleVariants: ["Playback unavailable. Try again."],
                  actions: [CPAlertAction(title: "OK", style: .default) { _ in
                    controller.dismissTemplate(animated: true, completion: nil)
                  }])
                controller.presentTemplate(alert, animated: true, completion: nil)
              }
              done()
            }
          } else {
            let child = CPListTemplate(title: title, sections: [])
            controller.pushTemplate(child, animated: true, completion: nil)
            self.populate(child, id: key)
            done()
          }
        }
        return item
      }
      if items.isEmpty {
        let retry = CPListItem(text: "Nothing available", detailText: "Tap to reload")
        retry.handler = { [weak self, weak list] _, done in
          if let list { self?.populate(list, id: id) }
          done()
        }
        items.append(retry)
      }
      list.updateSections([CPListSection(items: items)])
    }
  }
}
