import XCTest
@testable import NerraKeys

final class AppInfoTests: XCTestCase {
    func testDisplayName() { XCTAssertEqual(AppInfo.displayName, "Nerra Keys") }
    func testBundleIdentifier() { XCTAssertEqual(AppInfo.bundleIdentifier, "io.github.notajb.nerrakeys") }
    func testVersionIsSemver() {
        XCTAssertNotNil(AppInfo.version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression))
    }
    func testLocalNetworkUsageDeclared() { XCTAssertFalse((AppInfo.localNetworkUsage ?? "").isEmpty) }
}
