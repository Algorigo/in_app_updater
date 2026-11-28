import Flutter
import StoreKit
import UIKit

/// iOS has no in-app update API. This plugin compares the App Store version
/// with the installed one and opens the App Store page.
public class InAppUpdaterPlugin: NSObject, FlutterPlugin, InAppUpdaterHostApi,
  SKStoreProductViewControllerDelegate
{
  private let lookup: AppStoreLookup
  private let bundle: Bundle

  init(lookup: AppStoreLookup = AppStoreLookup(), bundle: Bundle = .main) {
    self.lookup = lookup
    self.bundle = bundle
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = InAppUpdaterPlugin()
    InAppUpdaterHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  func getInstalledVersion() throws -> String? {
    bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
  }

  func checkForUpdate(country: String?) async throws -> UpdateInfoMessage {
    let bundleId = try requireBundleId()
    let resolved = await StoreCountry.resolve(explicit: country)
    guard let app = try await lookup.lookup(bundleId: bundleId, country: resolved) else {
      throw UpdateErrors.appNotFound(bundleId: bundleId, country: resolved)
    }
    let installed = try getInstalledVersion()
    let osVersion = await MainActor.run { UIDevice.current.systemVersion }
    return Self.makeInfo(app: app, installedVersion: installed, osVersion: osVersion)
  }

  func startUpdate(flow: UpdateFlowMessage) async throws {
    throw UpdateErrors.unsupported("In-app update flows exist only on Android. Use openStore.")
  }

  func completeFlexibleUpdate() async throws {
    throw UpdateErrors.unsupported("Flexible updates exist only on Android.")
  }

  func openStore(appStoreId: String?, country: String?, inAppSheet: Bool) async throws {
    let id = try await resolveAppStoreId(appStoreId, country: country)
    if inAppSheet {
      try await presentProductSheet(appStoreId: id)
    } else {
      try await openAppStoreApp(appStoreId: id)
    }
  }

  static func makeInfo(app: StoreApp, installedVersion: String?, osVersion: String)
    -> UpdateInfoMessage
  {
    let newer = installedVersion.map {
      VersionComparator.compare($0, app.version) == .orderedAscending
    } ?? false
    let supported = app.minimumOsVersion.map {
      VersionComparator.compare(osVersion, $0) != .orderedAscending
    } ?? true
    return UpdateInfoMessage(
      availability: newer && supported ? .available : .notAvailable,
      installStatus: .unknown,
      installedVersion: installedVersion,
      immediateAllowed: false,
      flexibleAllowed: false,
      bytesDownloaded: 0,
      totalBytesToDownload: 0,
      storeVersion: app.version,
      appStoreId: String(app.trackId),
      storeUrl: app.trackViewUrl,
      releaseNotes: app.releaseNotes,
      minimumOsVersion: app.minimumOsVersion)
  }

  private func requireBundleId() throws -> String {
    guard let bundleId = bundle.bundleIdentifier else {
      throw UpdateErrors.checkFailed("The app has no bundle identifier.")
    }
    return bundleId
  }

  private func resolveAppStoreId(_ appStoreId: String?, country: String?) async throws -> String {
    if let appStoreId, !appStoreId.isEmpty { return appStoreId }
    let bundleId = try requireBundleId()
    let resolved = await StoreCountry.resolve(explicit: country)
    guard let app = try await lookup.lookup(bundleId: bundleId, country: resolved) else {
      throw UpdateErrors.appNotFound(bundleId: bundleId, country: resolved)
    }
    return String(app.trackId)
  }

  @MainActor
  private func openAppStoreApp(appStoreId: String) async throws {
    let candidates = [
      URL(string: "itms-apps://apps.apple.com/app/id\(appStoreId)"),
      URL(string: "https://apps.apple.com/app/id\(appStoreId)"),
    ].compactMap { $0 }
    for url in candidates {
      if await UIApplication.shared.open(url) { return }
    }
    throw PigeonError(
      code: UpdateErrors.storeUnavailable, message: "Could not open the App Store.", details: nil)
  }

  @MainActor
  private func presentProductSheet(appStoreId: String) async throws {
    guard let id = Int(appStoreId) else {
      throw UpdateErrors.checkFailed("Invalid App Store id '\(appStoreId)'.")
    }
    guard let presenter = Self.topViewController() else {
      throw PigeonError(
        code: UpdateErrors.storeUnavailable, message: "No view controller to present from.",
        details: nil)
    }
    let controller = SKStoreProductViewController()
    controller.delegate = self
    presenter.present(controller, animated: true)
    do {
      try await controller.loadProduct(withParameters: [
        SKStoreProductParameterITunesItemIdentifier: NSNumber(value: id)
      ])
    } catch {
      controller.dismiss(animated: true)
      throw PigeonError(
        code: UpdateErrors.storeUnavailable,
        message: "Could not load the App Store page: \(error.localizedDescription)", details: nil)
    }
  }

  public func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
    viewController.presentingViewController?.dismiss(animated: true)
  }

  @MainActor
  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap(\.windows)
    var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
