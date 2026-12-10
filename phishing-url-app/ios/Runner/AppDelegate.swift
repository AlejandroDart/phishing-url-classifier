import Flutter
import ImageIO
import UIKit
import UserNotifications
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let riskNotificationDelegate = RiskNotificationDelegate()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = riskNotificationDelegate
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    configureRiskNotifications(messenger: engineBridge.applicationRegistrar.messenger())
    let channel = FlutterMethodChannel(
      name: "detector_url/ocr",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let path = call.arguments as? String, !path.isEmpty else {
        result(FlutterError(code: "image_invalid", message: "La imagen no está disponible.", details: nil))
        return
      }

      DispatchQueue.global(qos: .userInitiated).async {
        let url = URL(fileURLWithPath: path)
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        let metadata = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) }
        let properties = metadata as? [String: Any]
        let orientationValue = properties?[kCGImagePropertyOrientation as String] as? NSNumber
        let orientation = orientationValue.flatMap { CGImagePropertyOrientation(rawValue: $0.uint32Value) } ?? .up

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(url: url, orientation: orientation)
        do {
          try handler.perform([request])
          let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
          DispatchQueue.main.async { result(lines.joined(separator: "\n")) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "ocr_failed", message: "No se pudo leer la imagen.", details: nil))
          }
        }
      }
    }
  }

  private func configureRiskNotifications(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "detector_url/risk_notifications", binaryMessenger: messenger)
    let center = UNUserNotificationCenter.current()
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isAllowed":
        center.getNotificationSettings { settings in
          let authorized = settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional
          let canDisplay = settings.alertSetting == .enabled ||
            settings.notificationCenterSetting == .enabled
          DispatchQueue.main.async { result(authorized && canDisplay) }
        }
      case "requestPermission":
        center.requestAuthorization(options: [.alert]) { _, error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "permission_failed", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }
      case "showAlert":
        center.getNotificationSettings { settings in
          guard settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional else {
            DispatchQueue.main.async { result(nil) }
            return
          }
          let content = UNMutableNotificationContent()
          content.title = "Posible phishing"
          content.body = "Revisa el resultado del análisis en LinkShield."
          let request = UNNotificationRequest(identifier: "phishing-risk", content: content, trigger: nil)
          center.add(request) { error in
            DispatchQueue.main.async {
              if let error = error {
                result(FlutterError(code: "notification_failed", message: error.localizedDescription, details: nil))
              } else {
                result(nil)
              }
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

private final class RiskNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list])
  }
}
