import Flutter
import UIKit
import UserNotifications
import WidgetKit

private var transitLive: Bool {
  let flags = Bundle.main.object(forInfoDictionaryKey: "TransitMode") as? String ?? ""
  let modes = flags.split(separator: ",").compactMap { flag -> String? in
    guard let bytes = Data(base64Encoded: String(flag)),
          let value = String(data: bytes, encoding: .utf8),
          value.hasPrefix("DATA_MODE=") else { return nil }
    return value
  }
  return modes == ["DATA_MODE=live"]
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let center = UNUserNotificationCenter.current()
  private let rideID = "greenway.ride"
  private let store = UserDefaults.standard
  private var channel: FlutterMethodChannel?
  private var ready = false
  private var pendingStop: String?
  private var group: UserDefaults? {
    guard transitLive,
          let name = Bundle.main.object(forInfoDictionaryKey: "TransitGroup") as? String else { return nil }
    guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) != nil else { return nil }
    return UserDefaults(suiteName: name)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    center.delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let bridge = FlutterMethodChannel(name: "greenway/ride",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel = bridge
    bridge.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  func openWidget(_ url: URL) -> Bool {
    guard url.absoluteString == "greenway://stop",
          let stop = group?.dictionary(forKey: "selection")?["stop"] as? String else { return false }
    if ready { channel?.invokeMethod("openStop", arguments: stop) }
    else { pendingStop = stop }
    return true
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let token = args["token"] as? String
    switch call.method {
    case "initialStop":
      result(pendingStop)
      pendingStop = nil
    case "ready":
      ready = true
      if let stop = pendingStop { channel?.invokeMethod("openStop", arguments: stop) }
      pendingStop = nil
      result(nil)
    case "pinStop":
      guard #available(iOS 14.0, *), let group = group,
            PropertyListSerialization.propertyList(args, isValidFor: .binary) else { result(false); return }
      group.set(args, forKey: "selection")
      WidgetCenter.shared.reloadTimelines(ofKind: "GreenWayStop")
      result(true)
    case "enable":
      center.requestAuthorization(options: [.alert, .sound]) { accepted, _ in
        DispatchQueue.main.async { result(accepted) }
      }
    case "schedule":
      guard let token = token, let event = (args["events"] as? [[String: Any]])?.first,
            let time = event["time"] as? NSNumber, let until = event["until"] as? NSNumber,
            until.doubleValue > Date().timeIntervalSince1970 * 1000 else { result(false); return }
      if store.string(forKey: rideID) == token,
         store.double(forKey: "warningTime") <= Date().timeIntervalSince1970 { result(true); return }
      clearRide()
      store.set(token, forKey: rideID)
      let due = time.doubleValue / 1000
      store.set(due, forKey: "warningTime")
      send(event, due: due, token: token, result: result)
    case "fire":
      guard let token = token, token == store.string(forKey: rideID),
            Date().timeIntervalSince1970 < store.double(forKey: "warningTime") else { result(false); return }
      // Early manual/GPS correction replaces the pending request.
      store.set(0, forKey: "warningTime")
      send(args, due: 0, token: token, result: result)
    case "skip", "cancel":
      if call.method == "cancel" || token == store.string(forKey: rideID) { clearRide() }
      result(true)
    default: result(false)
    }
  }

  private func clearRide() {
    store.removeObject(forKey: rideID)
    store.removeObject(forKey: "warningTime")
    center.removePendingNotificationRequests(withIdentifiers: [rideID])
    center.removeDeliveredNotifications(withIdentifiers: [rideID])
  }

  private func send(_ event: [String: Any], due: Double, token: String, result: @escaping FlutterResult) {
    let content = UNMutableNotificationContent()
    content.title = event["title"] as? String ?? "下車提醒"
    content.body = event["body"] as? String ?? ""
    content.sound = .default
    let delay = due - Date().timeIntervalSince1970
    let trigger = delay > 0 ? UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false) : nil
    let request = UNNotificationRequest(identifier: rideID, content: content, trigger: trigger)
    center.add(request) { error in
      DispatchQueue.main.async {
        let current = self.store.string(forKey: self.rideID) == token
        if error != nil && current { self.clearRide() }
        result(error == nil && current)
      }
    }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if notification.request.identifier == rideID { completionHandler([.alert, .sound]) }
    else { super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler) }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.identifier == rideID {
      if ready { channel?.invokeMethod("resumeRide", arguments: nil) }
      completionHandler()
    } else {
      super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
    }
  }
}
