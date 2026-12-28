import XCTest
import BassBoostCore
@testable import BassBoost

final class BassBoostAppTests: XCTestCase {
    func testPresetLibraryIsBundled() {
        XCTAssertEqual(PresetLibrary.all.count, 7)
    }
}