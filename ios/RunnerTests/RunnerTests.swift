import Flutter
import UIKit
import XCTest

class RunnerTests: XCTestCase {

  func testMediaPermissionPrompts() throws {
    for key in ["NSCameraUsageDescription", "NSPhotoLibraryUsageDescription", "NSMicrophoneUsageDescription"] {
      let description = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: key) as? String)
      XCTAssertFalse(description.isEmpty, key)
    }
  }

}
