import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // promemoria: le notifiche si vedono anche con l'app aperta e il tocco apre la nota
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let canale = FlutterMethodChannel(
      name: "tk-note/riquadri", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    canale.setMethodCallHandler { call, result in
      switch call.method {
      case "aggiorna":
        NoteCondivise.scrivi(Data((call.arguments as? String ?? "[]").utf8))
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "notaIniziale":
        result(Riquadri.daAprire)
        Riquadri.daAprire = 0
        Riquadri.pronto = true
      case "metti":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    Riquadri.canale = canale
  }
}

/// Nota toccata su un riquadro della schermata Home.
enum Riquadri {
  static var canale: FlutterMethodChannel?
  static var daAprire = 0
  static var pronto = false

  static func apri(_ contesti: Set<UIOpenURLContext>) {
    guard let u = contesti.map(\.url).first(where: { $0.scheme == "tk-note" }), let id = Int(u.lastPathComponent)
    else { return }
    if pronto { canale?.invokeMethod("apri", arguments: id) } else { daAprire = id }
  }
}
