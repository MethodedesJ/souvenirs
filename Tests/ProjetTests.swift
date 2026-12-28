import XCTest

final class ProjetTests: XCTestCase {
    func test_iphone_seulement() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIDeviceFamily") as? [Int], [1])
    }
}
