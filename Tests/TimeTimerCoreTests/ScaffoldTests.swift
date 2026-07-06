import XCTest
@testable import TimeTimerCore

final class ScaffoldTests: XCTestCase {
    func testCoreVersionIsNonEmpty() {
        XCTAssertFalse(coreVersion.isEmpty)
    }
}
