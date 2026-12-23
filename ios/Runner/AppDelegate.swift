import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterMethodChannel(
      name: "rijles/systeem",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      switch call.method {
      case "requestPermission":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      case "plan":
        plan(call.arguments as? [[String: String]] ?? [])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// `at` is wall-clock time ("2026-12-24T20:00"), so iOS follows zone and DST changes by itself.
private func plan(_ items: [[String: String]]) {
  let center = UNUserNotificationCenter.current()
  center.removeAllPendingNotificationRequests()
  center.removeAllDeliveredNotifications()
  for item in items {
    guard let at = item["at"] else { continue }
    let parts = at.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
    guard parts.count == 5 else { continue }
    let content = UNMutableNotificationContent()
    content.title = item["title"] ?? ""
    content.body = item["text"] ?? ""
    content.sound = .default
    let when = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4])
    let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
    center.add(UNNotificationRequest(identifier: at, content: content, trigger: trigger))
  }
}
