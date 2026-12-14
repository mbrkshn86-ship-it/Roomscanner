import XCTest
@testable import RoomScanner

final class ExporterTests: XCTestCase {
    func testFileSafe() {
        XCTAssertEqual(Exporter.fileSafe("Salon/1"), "Salon-1")
        XCTAssertEqual(Exporter.fileSafe("Yatak odası"), "Yatak odası")
        XCTAssertEqual(Exporter.fileSafe("  "), "Room")
    }

    func testExportKindsForObject() {
        XCTAssertEqual(Exporter.formats(for: .objectPolygons), ["usdz", "obj", "ply", "stl"])
        XCTAssertEqual(Exporter.formats(for: .objectColor), ["usdz", "obj", "ply", "stl"])
        XCTAssertEqual(Exporter.formats(for: .objectModel), ["usdz", "obj", "ply", "stl"])
        XCTAssertEqual(Exporter.formats(for: .objectDots), ["usdz", "ply", "obj"])
        XCTAssertEqual(Exporter.formats(for: .room), ["usdz", "obj", "pdf"])
    }

    func testPDFWritten() throws {
        let plan = PlanGeometry(walls: [.init(a: [0, 0], b: [4, 0]), .init(a: [4, 0], b: [4, 3])],
                                floors: [[[0, 0], [4, 0], [4, 3], [0, 3]]], area: 12)
        let meta = ScanMeta(id: UUID(), name: "Test", created: Date(), area: 12, isMerged: false)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
        _ = try Exporter.pdfFile(meta: meta, plan: plan, to: url)
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 500)
        XCTAssertEqual(String(decoding: data.prefix(5), as: UTF8.self), "%PDF-")
    }
}
