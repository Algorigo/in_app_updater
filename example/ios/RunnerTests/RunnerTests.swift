import XCTest

@testable import in_app_updater

final class RunnerTests: XCTestCase {

  func testVersionComparatorMatchesDartRules() {
    XCTAssertEqual(VersionComparator.compare("2.10.0", "2.9.9"), .orderedDescending)
    XCTAssertEqual(VersionComparator.compare("2.13.2", "2.13.3"), .orderedAscending)
    XCTAssertEqual(VersionComparator.compare("1.0", "1.0.0"), .orderedSame)
    XCTAssertEqual(VersionComparator.compare("2.13.3+136", "2.13.3"), .orderedSame)
    XCTAssertEqual(VersionComparator.compare("2.0.0-beta", "2.0.0"), .orderedSame)
  }

  func testCountryNormalizesAlpha3StorefrontCodes() {
    XCTAssertEqual(StoreCountry.normalize("KOR"), "kr")
    XCTAssertEqual(StoreCountry.normalize("USA"), "us")
    XCTAssertEqual(StoreCountry.normalize("JP"), "jp")
    XCTAssertNil(StoreCountry.normalize(""))
    XCTAssertNil(StoreCountry.normalize("K1"))
  }

  func testLookupUrlUsesHttpsAndLowercaseCountry() {
    let url = AppStoreLookup.url(bundleId: "com.example.app", country: "KR")
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
    XCTAssertEqual(components.scheme, "https")
    XCTAssertEqual(components.queryItems?.first { $0.name == "country" }?.value, "kr")
    XCTAssertEqual(components.queryItems?.first { $0.name == "bundleId" }?.value, "com.example.app")
  }

  func testParseReadsFirstResult() throws {
    let json = """
      {"resultCount":1,"results":[{"version":"2.13.2","trackId":1596889993,
      "trackViewUrl":"https://apps.apple.com/app/id1596889993","minimumOsVersion":"16.0",
      "releaseNotes":"Fixes"}]}
      """
    let app = try XCTUnwrap(AppStoreLookup.parse(Data(json.utf8)))
    XCTAssertEqual(app.version, "2.13.2")
    XCTAssertEqual(app.trackId, 1_596_889_993)
    XCTAssertEqual(app.minimumOsVersion, "16.0")
  }

  func testParseReturnsNilWhenTheStoreHasNoApp() throws {
    XCTAssertNil(try AppStoreLookup.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8)))
  }

  func testParseRejectsNonJson() {
    XCTAssertThrowsError(try AppStoreLookup.parse(Data("<html>".utf8)))
  }

  func testInfoReportsNewerStoreVersion() {
    let info = InAppUpdaterPlugin.makeInfo(
      app: app(version: "2.0.0", minimumOs: "15.0"), installedVersion: "1.9.0", osVersion: "17.0")
    XCTAssertEqual(info.availability, .available)
    XCTAssertEqual(info.storeVersion, "2.0.0")
    XCTAssertEqual(info.appStoreId, "42")
    XCTAssertFalse(info.immediateAllowed)
  }

  func testInfoReportsNoUpdateWhenInstalledIsNewer() {
    let info = InAppUpdaterPlugin.makeInfo(
      app: app(version: "2.13.2", minimumOs: nil), installedVersion: "2.13.3", osVersion: "17.0")
    XCTAssertEqual(info.availability, .notAvailable)
  }

  func testInfoReportsNoUpdateWhenTheDeviceOsIsTooOld() {
    let info = InAppUpdaterPlugin.makeInfo(
      app: app(version: "2.0.0", minimumOs: "18.0"), installedVersion: "1.0.0", osVersion: "17.4")
    XCTAssertEqual(info.availability, .notAvailable)
  }

  private func app(version: String, minimumOs: String?) -> StoreApp {
    StoreApp(
      version: version, trackId: 42, trackViewUrl: nil, releaseNotes: nil,
      minimumOsVersion: minimumOs)
  }
}
