import XCTest
@testable import Tray

final class ExtraBrightnessTests: XCTestCase {
    /// Le blanc poussé, en nits, pour un pic d'écran de 1600 nits.
    private func white(at nits: Double) -> Double {
        nits * ExtraBrightness.factor(headroom: 1600 / nits)
    }

    func testStaysUnderTheSustainedLimit() {
        for nits in stride(from: 50.0, through: 1000, by: 10) {
            XCTAssertLessThanOrEqual(white(at: nits), 1000.001, "\(nits) nits")
        }
    }

    func testDoublesTheUsualMaximum() {
        XCTAssertEqual(white(at: 500), 1000, accuracy: 0.001)
        XCTAssertEqual(ExtraBrightness.factor(headroom: 16), 2)
    }

    func testNeverDarkens() {
        XCTAssertEqual(ExtraBrightness.factor(headroom: 1), 1)
        XCTAssertEqual(ExtraBrightness.factor(headroom: 0), 1)
    }

    func testStatus() {
        typealias Tool = ExtraBrightness
        XCTAssertEqual(Tool.status(headroom: nil, heat: .nominal, settled: true), .noScreen)
        XCTAssertEqual(Tool.status(headroom: 4, heat: .fair, settled: true), .on)
        XCTAssertEqual(Tool.status(headroom: 4, heat: .serious, settled: true), .hot)
        XCTAssertEqual(Tool.status(headroom: 1.2, heat: .nominal, settled: false), .on)
        XCTAssertEqual(Tool.status(headroom: 1.2, heat: .nominal, settled: true), .noRoom)
    }
}
