import XCTest
import simd
import CoreGraphics
@testable import RoomScanner

@MainActor
final class ScanStoreTests: XCTestCase {
    // XCTest makes a new instance per test, so each test gets its own empty folder.
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func samplePlan(area: Float = 12) -> PlanGeometry {
        PlanGeometry(walls: [.init(a: [0, 0], b: [3, 0])], floors: [[[0, 0], [3, 0], [3, 4]]], area: area)
    }

    func testSaveAndReload() throws {
        let store = ScanStore(root: root)
        let usdz = root.appendingPathComponent("tmp.usdz")
        try Data("x".utf8).write(to: usdz)
        let meta = try store.save(name: "Salon", plan: samplePlan(), roomJSON: Data("{}".utf8), usdzURL: usdz, isMerged: false)

        let again = ScanStore(root: root)
        XCTAssertEqual(again.scans, [meta])
        XCTAssertEqual(again.scans.first?.area, 12)
        XCTAssertEqual(again.plan(for: meta.id), samplePlan())
        XCTAssertNotNil(again.roomData(for: meta.id))
        XCTAssertTrue(again.hasModel(meta.id))
    }

    func testEmptyNameDefaults() throws {
        let store = ScanStore(root: root)
        let meta = try store.save(name: "   ", plan: samplePlan(), roomJSON: nil, usdzURL: nil, isMerged: false)
        XCTAssertEqual(meta.name, "Room 1")
    }

    func testRenameTrimsWhitespace() throws {
        let store = ScanStore(root: root)
        let meta = try store.save(name: "A", plan: samplePlan(), roomJSON: nil, usdzURL: nil, isMerged: false)
        try store.rename(meta.id, to: "  Yatak odası ")
        XCTAssertEqual(ScanStore(root: root).scans.first?.name, "Yatak odası")
    }

    func testDelete() throws {
        let store = ScanStore(root: root)
        let meta = try store.save(name: "A", plan: samplePlan(), roomJSON: nil, usdzURL: nil, isMerged: false)
        try store.delete(meta.id)
        XCTAssertTrue(store.scans.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(for: meta.id).path))
    }

    func testLegacyMetaDecodesAsRoom() throws {
        let json = #"{"id":"6F1D7A39-1E0B-4C55-9D6A-2B1C3D4E5F60","name":"Salon","created":700000000,"area":12.5,"isMerged":false}"#
        let meta = try JSONDecoder().decode(ScanMeta.self, from: Data(json.utf8))
        XCTAssertEqual(meta.kind, .room)
        XCTAssertNil(meta.size)
        XCTAssertEqual(meta.name, "Salon")
    }

    func testSaveObjectKindAndSize() throws {
        let store = ScanStore(root: root)
        let empty = PlanGeometry(walls: [], floors: [], area: 0)
        let meta = try store.save(name: "", plan: empty, roomJSON: nil, usdzURL: nil, isMerged: false,
                                  kind: .objectPolygons, size: [0.3, 0.2, 0.4])
        XCTAssertEqual(meta.name, "Object 1")
        let again = ScanStore(root: root).scans.first
        XCTAssertEqual(again?.kind, .objectPolygons)
        XCTAssertEqual(again?.size, SIMD3<Float>(0.3, 0.2, 0.4))
    }

    func testCorruptFolderSkipped() throws {
        let store = ScanStore(root: root)
        try store.save(name: "Good", plan: samplePlan(), roomJSON: nil, usdzURL: nil, isMerged: false)
        let bad = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: bad.appendingPathComponent("meta.json"))
        store.reload()
        XCTAssertEqual(store.scans.map(\.name), ["Good"])
    }
}

final class PlanGeometryTests: XCTestCase {
    func testSegmentLength() {
        XCTAssertEqual(PlanGeometry.Segment(a: [0, 0], b: [3, 4]).length, 5, accuracy: 0.0001)
    }

    func testMapperFitsInsideRect() {
        let plan = PlanGeometry(walls: [.init(a: [-2, -1], b: [6, 3])], floors: [], area: 0)
        let rect = CGRect(x: 10, y: 20, width: 200, height: 300)
        let map = plan.mapper(into: rect, padding: 20)
        for p in plan.allPoints {
            let q = map(p)
            XCTAssertTrue(rect.insetBy(dx: 19.9, dy: 19.9).contains(q), "\(q) outside")
        }
    }

    func testMapperEmptyPlanCentres() {
        let map = PlanGeometry(walls: [], floors: [], area: 0).mapper(into: CGRect(x: 0, y: 0, width: 100, height: 50), padding: 0)
        XCTAssertEqual(map([9, 9]), CGPoint(x: 50, y: 25))
    }
}
