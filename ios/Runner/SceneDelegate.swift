import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
  ) {
    Riquadri.apri(connectionOptions.urlContexts)
    TkCoppia.apri(connectionOptions.urlContexts)
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    Riquadri.apri(URLContexts)
    TkCoppia.apri(URLContexts)
    super.scene(scene, openURLContexts: URLContexts)
  }
}
