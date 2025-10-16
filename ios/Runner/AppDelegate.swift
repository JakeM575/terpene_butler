// ios/Runner/AppDelegate.swift
import UIKit
import Flutter
import FirebaseCore
import MapKit
import Contacts
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {

  // MARK: UIApplicationDelegate
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // 1) Create Flutter engine FIRST so the binaryMessenger exists
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)

    // 2) Register all plugins AFTER the engine (fixes channel-error from firebase_core)
    GeneratedPluginRegistrant.register(with: self)

    // 3) Configure Firebase once (after plugins is fine; before is also OK)
    if FirebaseApp.app() == nil {
      FirebaseApp.configure()
    }

    // 4) (Optional) if you handle notifications natively
    UNUserNotificationCenter.current().delegate = self

    // 5) Wire MapKit Nearby channel once a FlutterViewController exists (scene-safe)
    wireNearbyChannelSoon()

    return ok
  }

  // MARK: - Scene-aware FlutterViewController lookup
  private func currentFlutterViewController() -> FlutterViewController? {
    // Traditional root (iOS 12 and earlier)
    if let vc = window?.rootViewController as? FlutterViewController { return vc }

    // Scene-based (iOS 13+)
    for scene in UIApplication.shared.connectedScenes {
      guard scene.activationState == .foregroundActive,
            let ws = scene as? UIWindowScene else { continue }

      if let key = ws.windows.first(where: { $0.isKeyWindow }),
         let vc = key.rootViewController as? FlutterViewController {
        return vc
      }
      if let vc = ws.windows.first?.rootViewController as? FlutterViewController {
        return vc
      }
    }
    return nil
  }

  // Retry for a short window because Flutter may attach its rootVC a tick later
  private func wireNearbyChannelSoon(tries: Int = 0) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      guard let self = self else { return }
      if let controller = self.currentFlutterViewController() {
        self.installNearbyChannel(on: controller)
      } else if tries < 40 {
        self.wireNearbyChannelSoon(tries: tries + 1) // ~2 seconds total
      }
    }
  }

  // MARK: - Method channel (nearby_search)
  private func installNearbyChannel(on controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "nearby_search",
      binaryMessenger: controller.binaryMessenger
    )

    channel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: "AppDelegate deallocated", details: nil))
        return
      }

      switch call.method {
      case "searchNearby": // { query: String, location: String, limit?: Int }
        guard let args = call.arguments as? [String: Any],
              let query = args["query"] as? String,
              let location = args["location"] as? String else {
          result([]); return
        }
        let limit = (args["limit"] as? NSNumber)?.intValue ?? 20
        self.performSearch(query: query, location: location, limit: limit, completion: result)

      case "search": // legacy: { q: String, limit?: Int }
        guard let args = call.arguments as? [String: Any],
              let q = args["q"] as? String else {
          result([]); return
        }
        let limit = (args["limit"] as? NSNumber)?.intValue ?? 20
        self.performSearch(query: q, location: "", limit: limit, completion: result)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - MapKit helpers
  private func performSearch(
    query: String,
    location: String,
    limit: Int,
    completion: @escaping FlutterResult
  ) {
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = query

    let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty {
      CLGeocoder().geocodeAddressString(trimmed) { [weak self] placemarks, _ in
        if let coord = placemarks?.first?.location?.coordinate {
          request.region = MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)
          )
        }
        self?.executeSearch(request: request, limit: limit, completion: completion)
      }
    } else {
      executeSearch(request: request, limit: limit, completion: completion)
    }
  }

  private func executeSearch(
    request: MKLocalSearch.Request,
    limit: Int,
    completion: @escaping FlutterResult
  ) {
    MKLocalSearch(request: request).start { response, _ in
      guard let items = response?.mapItems, !items.isEmpty else {
        completion([]); return
      }
      let formatter = CNPostalAddressFormatter()
      let results: [[String: Any]] = items.prefix(limit).map { item in
        let addr: String = {
          if let pa = item.placemark.postalAddress {
            return formatter.string(from: pa).replacingOccurrences(of: "\n", with: ", ")
          }
          return item.placemark.title ?? ""
        }()
        return [
          "id": item.placemark.name.map { "apple-\($0)-\(addr)" } ?? UUID().uuidString,
          "name": item.name ?? (item.placemark.name ?? "Unknown"),
          "address": addr,
          "lat": item.placemark.coordinate.latitude,
          "lon": item.placemark.coordinate.longitude,
          "phone": item.phoneNumber ?? "",
          "website": item.url?.absoluteString ?? ""
        ]
      }
      completion(results)
    }
  }
}
