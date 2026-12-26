import Flutter
import UIKit
import UserNotifications

/// What Dart asks of iOS. There is no way for an app to read messages here: they come from a shortcut, by the
/// link lemad://add?text=...
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static var waiting: [[String: Any]] = []
  static var channel: FlutterMethodChannel?
  static var ready = false
  private var opened: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LemadNative") else { return }
    let channel = FlutterMethodChannel(name: "lemad/native", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    AppDelegate.channel = channel
  }

  static func take(_ url: URL) {
    guard url.scheme == "lemad", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
    func value(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }
    guard let text = value("text"), !text.isEmpty else { return }
    waiting.append(["sender": value("from") ?? "", "body": text, "date": Int(Date().timeIntervalSince1970 * 1000)])
    if ready { channel?.invokeMethod("arrived", arguments: nil) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "ready":
      AppDelegate.ready = true
      result(opened)
      opened = nil
    case "drain":
      result(AppDelegate.waiting)
      AppDelegate.waiting = []
    case "canNotify":
      center.getNotificationSettings { s in
        DispatchQueue.main.async { result(s.authorizationStatus == .authorized) }
      }
    case "askNotify":
      center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "notify":
      guard let a = call.arguments as? [String: Any] else { return result(nil) }
      let content = UNMutableNotificationContent()
      content.title = a["title"] as? String ?? ""
      content.body = a["body"] as? String ?? ""
      content.userInfo = ["payload": a["payload"] as? String ?? ""]
      center.add(UNNotificationRequest(identifier: "\(a["id"] ?? 0)", content: content, trigger: nil))
      result(nil)
    case "schedule":
      center.removePendingNotificationRequests(withIdentifiers: ["daily"])
      if let a = call.arguments as? [String: Any], a["on"] as? Bool == true, let minute = a["minute"] as? Int {
        // iOS does not run the app at a set time, so this one cannot know the sums of the day.
        let content = UNMutableNotificationContent()
        content.title = "Your day in money"
        content.body = "See what came in and what went out today."
        content.userInfo = ["payload": "day"]
        let at = DateComponents(hour: minute / 60, minute: minute % 60)
        center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: true)))
      }
      result(nil)
    case "open":
      guard let s = call.arguments as? String, let url = URL(string: s) else { return result(false) }
      UIApplication.shared.open(url) { result($0) }
    case "appSettings":
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return result(false) }
      UIApplication.shared.open(url) { result($0) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let p = response.notification.request.content.userInfo["payload"] as? String, !p.isEmpty {
      if AppDelegate.ready { AppDelegate.channel?.invokeMethod("opened", arguments: p) } else { opened = p }
    }
    completionHandler()
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list])
  }
}
