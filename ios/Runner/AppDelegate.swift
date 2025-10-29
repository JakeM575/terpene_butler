// ios/Runner/AppDelegate.swift
import UIKit
import Flutter
import FirebaseCore

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if FirebaseApp.app() == nil {
      FirebaseApp.configure()
    }
    GeneratedPluginRegistrant.register(with: self)
    // Register a MethodChannel for the in-app NearbySearch helper so
    // the Dart side (MethodChannel 'nearby_search') has a native
    // implementation on iOS. NearbySearch is implemented in
    // ios/NearbySearch.swift and exposes a static `search` helper.
    if let controller = window?.rootViewController as? FlutterViewController {
      let nearbyChannel = FlutterMethodChannel(name: "nearby_search",
                                                binaryMessenger: controller.binaryMessenger)
      nearbyChannel.setMethodCallHandler { call, result in
        switch call.method {
        case "searchNearby":
          guard let args = call.arguments as? [String: Any] else {
            result(FlutterError(code: "bad_args", message: "Missing arguments", details: nil))
            return
          }
          let query = args["query"] as? String ?? ""
          let limit = args["limit"] as? Int ?? 20
          NearbySearch.search(query: query, limit: limit) { items in
            // Return the array of maps back to Dart
            result(items)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
