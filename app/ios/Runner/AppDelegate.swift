import Contacts
import Flutter
import MessageUI
import UIKit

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DuouPhone") {
      Phone.register(with: registrar)
    }
  }
}

/// The phone tool on iOS (MainActivity.kt does it on Android). iOS lets an app open other apps by
/// their URL scheme and fill in a text for the user to send, but not set Clock alarms or send on its own.
class Phone: NSObject, FlutterPlugin, MFMessageComposeViewControllerDelegate {
  private var pending: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "duou/phone", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(Phone(), channel: channel)
  }

  // Apps people ask for by name, and the URL that opens each.
  private static let schemes: [String: String] = [
    "maps": "maps://", "apple maps": "maps://", "google maps": "comgooglemaps://", "music": "music://",
    "apple music": "music://", "spotify": "spotify://", "youtube": "youtube://", "messages": "sms:",
    "mail": "message://", "calendar": "calshow://", "photos": "photos-redirect://", "notes": "mobilenotes://",
    "shortcuts": "shortcuts://", "app store": "itms-apps://", "whatsapp": "whatsapp://", "instagram": "instagram://",
    "telegram": "tg://", "messenger": "fb-messenger://", "facebook": "fb://", "safari": "x-web-search://",
    "clock": "clock-alarm://", "alarms": "clock-alarm://", "timers": "clock-timer://", "camera": "camera://",
    "phone": "tel://", "settings": UIApplication.openSettingsURLString,
  ]

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "run", let a = call.arguments as? [String: Any] else {
      return result(FlutterMethodNotImplemented)
    }
    let fail = { (text: String) in result(FlutterError(code: "phone", message: text, details: nil)) }
    switch a["action"] as? String {
    case "open_app":
      let name = (a["app"] as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased()
      guard let url = Phone.schemes[name].flatMap(URL.init(string:)) else {
        return fail("iOS only lets me open apps I know by name: \(Phone.schemes.keys.sorted().joined(separator: ", ")).")
      }
      open(url, "Opened \(name).", result)
    case "show_alarms": open(URL(string: "clock-alarm://")!, "Opened the alarms.", result)
    case "show_timers": open(URL(string: "clock-timer://")!, "Opened the timers.", result)
    case "set_alarm", "dismiss_alarm", "set_timer", "dismiss_timer":
      fail("iOS doesn't let apps set or stop Clock alarms and timers. Use set_reminder instead, or show_alarms so the user can do it.")
    case "send_sms": sendSms(a, result)
    default: fail("Unknown action \(a["action"] ?? "none")")
    }
  }

  private func open(_ url: URL, _ done: String, _ result: @escaping FlutterResult) {
    UIApplication.shared.open(url) { ok in
      ok ? result(done) : result(FlutterError(code: "phone", message: "That app isn't installed.", details: nil))
    }
  }

  // MARK: Texting

  private func sendSms(_ a: [String: Any], _ result: @escaping FlutterResult) {
    let to = (a["to"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    let text = a["text"] as? String ?? ""
    guard !to.isEmpty, !text.isEmpty else {
      return result(FlutterError(code: "phone", message: "to and text are required", details: nil))
    }
    guard MFMessageComposeViewController.canSendText() else {
      return result(FlutterError(code: "phone", message: "This iPhone can't send text messages.", details: nil))
    }
    // A number goes straight in; a name is looked up in contacts.
    if to.allSatisfy({ "+0123456789 ()-".contains($0) }) { return compose(to, to, text, result) }
    CNContactStore().requestAccess(for: .contacts) { granted, _ in
      DispatchQueue.main.async {
        guard granted else {
          return result(FlutterError(code: "phone", message: "Duou isn't allowed to read contacts. Turn it on in Settings, or give me the number.", details: nil))
        }
        let found = Phone.findContact(to)
        let exact = found.filter { $0.name.lowercased() == to.lowercased() }
        let pick = exact.count == 1 ? exact : found
        if pick.isEmpty {
          return result(FlutterError(code: "phone", message: "No contact called \(to) with a phone number.", details: nil))
        }
        if pick.count > 1 {
          let names = pick.map(\.name).joined(separator: ", ")
          return result(FlutterError(code: "phone", message: "Several contacts match: \(names). Ask which one.", details: nil))
        }
        self.compose(pick[0].number, pick[0].name, text, result)
      }
    }
  }

  /// Contacts whose name matches, with a mobile number first when they have several.
  private static func findContact(_ query: String) -> [(name: String, number: String)] {
    let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactPhoneNumbersKey as CNKeyDescriptor]
    let people = (try? CNContactStore().unifiedContacts(matching: CNContact.predicateForContacts(matchingName: query), keysToFetch: keys)) ?? []
    return people.compactMap { c in
      let mobile = c.phoneNumbers.first { $0.label == CNLabelPhoneNumberMobile || $0.label == CNLabelPhoneNumberiPhone }
      guard let number = (mobile ?? c.phoneNumbers.first)?.value.stringValue, let name = CNContactFormatter.string(from: c, style: .fullName) else { return nil }
      return (name, number)
    }
  }

  /// iOS never sends on an app's behalf: the message opens filled in and the user taps send.
  private func compose(_ number: String, _ name: String, _ text: String, _ result: @escaping FlutterResult) {
    guard let top = Phone.topController() else {
      return result(FlutterError(code: "phone", message: "Duou has to be open on screen to text.", details: nil))
    }
    let vc = MFMessageComposeViewController()
    vc.recipients = [number]
    vc.body = text
    vc.messageComposeDelegate = self
    pending = { r in result(r is FlutterError ? r : "\(r as? String ?? "") (to \(name))") }
    top.present(vc, animated: true)
  }

  func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith outcome: MessageComposeResult) {
    controller.dismiss(animated: true)
    switch outcome {
    case .sent: pending?("Sent.")
    case .cancelled: pending?(FlutterError(code: "phone", message: "The user closed the message without sending it.", details: nil))
    default: pending?(FlutterError(code: "phone", message: "The message didn't send.", details: nil))
    }
    pending = nil
  }

  private static func topController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)
    var top = window?.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top
  }
}
