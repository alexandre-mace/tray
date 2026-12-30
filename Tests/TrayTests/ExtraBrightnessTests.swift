import AppKit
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
        XCTAssertEqual(Tool.status(headroom: nil, heat: .nominal, blocked: false, settled: true), .noScreen)
        XCTAssertEqual(Tool.status(headroom: 4, heat: .fair, blocked: false, settled: true), .on)
        XCTAssertEqual(Tool.status(headroom: 4, heat: .serious, blocked: false, settled: true), .hot)
        XCTAssertEqual(Tool.status(headroom: 4, heat: .nominal, blocked: true, settled: true), .paused)
        XCTAssertEqual(Tool.status(headroom: 1.2, heat: .nominal, blocked: false, settled: false), .on)
        XCTAssertEqual(Tool.status(headroom: 1.2, heat: .nominal, blocked: false, settled: true), .noRoom)
    }

    private func veil() throws -> Veil {
        guard let veil = Veil(frame: NSRect(x: 0, y: 0, width: 2, height: 2)) else { throw XCTSkip("Pas de Metal") }
        return veil
    }

    private func run(_ veil: Veil, showing: Bool, for seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end {
            if showing { veil.show(frame: NSRect(x: 0, y: 0, width: 2, height: 2), factor: 1) }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        }
    }

    /// Une panne doit se voir avant que macOS ne montre le voile seul, une seconde après.
    func testNoticesAStalledPainter() throws {
        let veil = try veil()
        defer { veil.close() }
        run(veil, showing: true, for: 1.5)
        XCTAssertTrue(veil.seen)
        XCTAssertFalse(veil.late)
        veil.freeze()
        run(veil, showing: true, for: 0.8)
        XCTAssertTrue(veil.late)
    }

    /// macOS jette les images d'une fenêtre invisible : elles ne comptent pas comme affichées.
    func testIgnoresDroppedFrames() throws {
        let veil = try veil()
        defer { veil.close() }
        run(veil, showing: false, for: 0.9)
        XCTAssertFalse(veil.seen)
        XCTAssertTrue(veil.late)
    }
}
