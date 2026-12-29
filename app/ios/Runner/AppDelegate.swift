import Flutter
import PhotosUI
import UIKit
import UserNotifications
import Vision

/// What Dart asks of iOS. There is no way for an app to read messages here: they come from a shortcut, by the
/// link lemad://add?text=...
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static var waiting: [[String: Any]] = []
  static var channel: FlutterMethodChannel?
  static var ready = false
  private static var opened: String?
  private let pictures = Pictures()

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
    guard url.scheme == "lemad" else { return }
    if url.host == "g" {
      let payload = "link:" + url.absoluteString
      if ready { channel?.invokeMethod("opened", arguments: payload) } else { opened = payload }
      return
    }
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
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
      result(AppDelegate.opened)
      AppDelegate.opened = nil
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
        content.title = a["title"] as? String ?? "Lemad"
        content.body = a["body"] as? String ?? ""
        content.userInfo = ["payload": "day"]
        let at = DateComponents(hour: minute / 60, minute: minute % 60)
        center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: true)))
      }
      result(nil)
    case "readPicture":
      pictures.ask(camera: call.arguments as? String == "camera", result)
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
      if AppDelegate.ready { AppDelegate.channel?.invokeMethod("opened", arguments: p) } else { AppDelegate.opened = p }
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

/// Reads the text and the QR codes of a picture, on the phone. The picture is not kept.
final class Pictures: NSObject, PHPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  private var result: FlutterResult?

  func ask(camera: Bool, _ result: @escaping FlutterResult) {
    self.result?(nil)
    self.result = nil
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
    var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let next = top?.presentedViewController { top = next }
    guard let from = top else { return result(nil) }
    self.result = result
    if camera {
      guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return fail("no camera") }
      let c = UIImagePickerController()
      c.sourceType = .camera
      c.delegate = self
      from.present(c, animated: true)
    } else {
      var set = PHPickerConfiguration()
      set.filter = .images
      let c = PHPickerViewController(configuration: set)
      c.delegate = self
      // Swiping it away would not be told otherwise.
      c.isModalInPresentation = true
      from.present(c, animated: true)
    }
  }

  private func answer(_ value: Any?) {
    DispatchQueue.main.async {
      self.result?(value)
      self.result = nil
    }
  }

  private func fail(_ why: String) { answer(FlutterError(code: "failed", message: why, details: nil)) }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let one = results.first?.itemProvider else { return answer(nil) }
    guard one.canLoadObject(ofClass: UIImage.self) else { return fail("no picture") }
    one.loadObject(ofClass: UIImage.self) { image, _ in
      if let image = image as? UIImage { self.read(image) } else { self.fail("no picture") }
    }
  }

  func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
    picker.dismiss(animated: true)
    if let image = info[.originalImage] as? UIImage { read(image) } else { fail("no picture") }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    answer(nil)
  }

  private func read(_ image: UIImage) {
    guard let picture = image.cgImage else { return fail("no picture") }
    let up: CGImagePropertyOrientation
    switch image.imageOrientation {
    case .down: up = .down
    case .left: up = .left
    case .right: up = .right
    case .upMirrored: up = .upMirrored
    case .downMirrored: up = .downMirrored
    case .leftMirrored: up = .leftMirrored
    case .rightMirrored: up = .rightMirrored
    default: up = .up
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let text = VNRecognizeTextRequest()
      text.recognitionLevel = .accurate
      // References are no words, and must not be made into some.
      text.usesLanguageCorrection = false
      let codes = VNDetectBarcodesRequest()
      codes.symbologies = [.qr]
      let handler = VNImageRequestHandler(cgImage: picture, orientation: up)
      do {
        try handler.perform([text])
      } catch {
        return self.fail(error.localizedDescription)
      }
      try? handler.perform([codes])
      let lines = (text.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap { $0.topCandidates(1).first?.string }
      self.answer(["text": lines.joined(separator: "\n"), "codes": (codes.results ?? []).compactMap { $0.payloadStringValue }])
    }
  }
}
