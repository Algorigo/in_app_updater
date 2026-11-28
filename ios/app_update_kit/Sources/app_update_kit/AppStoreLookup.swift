import Foundation
import StoreKit

/// Error codes shared with the Dart side (`lib/src/errors.dart`).
enum UpdateErrors {
  static let appNotFoundInStore = "APP_NOT_FOUND_IN_STORE"
  static let checkFailed = "CHECK_FAILED"
  static let storeUnavailable = "STORE_UNAVAILABLE"
  static let unsupported = "UNSUPPORTED"

  static func appNotFound(bundleId: String, country: String) -> PigeonError {
    PigeonError(
      code: appNotFoundInStore,
      message: "The App Store has no app \(bundleId) in country '\(country)'.",
      details: country)
  }

  static func checkFailed(_ message: String) -> PigeonError {
    PigeonError(code: checkFailed, message: message, details: nil)
  }

  static func unsupported(_ message: String) -> PigeonError {
    PigeonError(code: unsupported, message: message, details: nil)
  }
}

/// One app as the iTunes Lookup API describes it.
struct StoreApp: Equatable {
  let version: String
  let trackId: Int
  let trackViewUrl: String?
  let releaseNotes: String?
  let minimumOsVersion: String?
}

/// Reads the App Store version through the iTunes Lookup API.
///
/// The API only finds an app in a storefront country where it is released, so
/// the country matters: an app released only in Korea returns no result
/// without `country=kr`.
final class AppStoreLookup {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  /// Returns nil when the App Store has no app with this bundle id in
  /// [country].
  func lookup(bundleId: String, country: String) async throws -> StoreApp? {
    var request = URLRequest(url: Self.url(bundleId: bundleId, country: country))
    request.cachePolicy = .reloadIgnoringLocalCacheData
    request.timeoutInterval = 15

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      throw UpdateErrors.checkFailed("App Store lookup failed: \(error.localizedDescription)")
    }
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw UpdateErrors.checkFailed("App Store lookup returned HTTP \(http.statusCode).")
    }
    return try Self.parse(data)
  }

  static func url(bundleId: String, country: String) -> URL {
    var components = URLComponents(string: "https://itunes.apple.com/lookup")!
    components.queryItems = [
      URLQueryItem(name: "bundleId", value: bundleId),
      URLQueryItem(name: "country", value: country.lowercased()),
      // The response carries `max-age=86400`; a unique query avoids cached copies.
      URLQueryItem(name: "_", value: String(Int(Date().timeIntervalSince1970))),
    ]
    return components.url!
  }

  static func parse(_ data: Data) throws -> StoreApp? {
    guard
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let results = json["results"] as? [[String: Any]]
    else {
      throw UpdateErrors.checkFailed("App Store lookup returned an unexpected response.")
    }
    guard let first = results.first else { return nil }
    guard let version = first["version"] as? String, let trackId = first["trackId"] as? Int else {
      throw UpdateErrors.checkFailed("App Store lookup result has no version or trackId.")
    }
    return StoreApp(
      version: version,
      trackId: trackId,
      trackViewUrl: first["trackViewUrl"] as? String,
      releaseNotes: first["releaseNotes"] as? String,
      minimumOsVersion: first["minimumOsVersion"] as? String)
  }
}

/// Picks the App Store country to look in.
enum StoreCountry {
  /// [explicit] when valid, otherwise the device's App Store storefront, then
  /// its region setting, then `us`.
  static func resolve(explicit: String?) async -> String {
    if let explicit = normalize(explicit) { return explicit }
    if let storefront = await storefrontCountry() { return storefront }
    return normalize(regionCode(of: Locale.current)) ?? "us"
  }

  /// Accepts ISO 3166-1 alpha-2 (`KR`) or alpha-3 (`KOR`) and returns lowercase alpha-2.
  static func normalize(_ code: String?) -> String? {
    guard let code = code?.trimmingCharacters(in: .whitespaces), !code.isEmpty else { return nil }
    if code.count == 2, code.allSatisfy(\.isLetter) { return code.lowercased() }
    if code.count == 3, code.allSatisfy(\.isLetter),
      let region = regionCode(of: Locale(identifier: "und_\(code.uppercased())")),
      region.count == 2
    {
      return region.lowercased()
    }
    return nil
  }

  private static func regionCode(of locale: Locale) -> String? {
    if #available(iOS 16, *) {
      return locale.region?.identifier
    }
    return locale.regionCode
  }

  /// StoreKit reports the storefront as alpha-3. Gives up after two seconds.
  private static func storefrontCountry() async -> String? {
    await withTaskGroup(of: String?.self) { group in
      group.addTask { normalize(await Storefront.current?.countryCode) }
      group.addTask {
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }
}

/// Compares version names numerically per dot-separated part, like the Dart
/// `compareVersions`.
enum VersionComparator {
  static func compare(_ a: String, _ b: String) -> ComparisonResult {
    let left = parts(a)
    let right = parts(b)
    for i in 0..<max(left.count, right.count) {
      let l = i < left.count ? left[i] : 0
      let r = i < right.count ? right[i] : 0
      if l != r { return l < r ? .orderedAscending : .orderedDescending }
    }
    return .orderedSame
  }

  private static func parts(_ version: String) -> [Int] {
    let core = version.trimmingCharacters(in: .whitespaces)
      .split(whereSeparator: { $0 == "+" || $0 == "-" || $0 == " " })
      .first.map(String.init) ?? ""
    return core.split(separator: ".", omittingEmptySubsequences: false).map { part in
      Int(part.prefix(while: \.isNumber)) ?? 0
    }
  }
}
