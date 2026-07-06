import XCTest
@testable import FocusDialCore

final class ScaffoldTests: XCTestCase {
    func testCoreVersionIsNonEmpty() {
        XCTAssertFalse(coreVersion.isEmpty)
    }
}
