import XCTest
@testable import WorkspaceUI

final class WorkspaceSmokeTests: XCTestCase {
    func testModuleLoads() {
        XCTAssertFalse(NodeStyles.all.isEmpty)
    }
}
