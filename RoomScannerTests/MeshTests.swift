import XCTest
import simd
@testable import RoomScanner

final class MeshTests: XCTestCase {
    /// Two triangles: one near the origin, one far away.
    private let mesh = MeshData(
        vertices: [[0, 0, 0], [0.1, 0, 0], [0, 0.1, 0], [5, 5, 5], [5.1, 5, 5], [5, 5.1, 5]],
        faces: [[0, 1, 2], [3, 4, 5]])

    func testClipKeepsInside() {
        let out = MeshMath.clip(mesh, center: [0, 0, 0], size: 0.5)
        XCTAssertEqual(out.faces.count, 1)
        XCTAssertEqual(out.vertices.count, 3)
    }

    func testClipOutsideIsEmpty() {
        let out = MeshMath.clip(mesh, center: [-3, -3, -3], size: 0.5)
        XCTAssertTrue(out.isEmpty)
        XCTAssertTrue(out.vertices.isEmpty)
    }

    func testClipReindexes() {
        let out = MeshMath.clip(mesh, center: [5, 5, 5], size: 0.5)
        XCTAssertEqual(out.faces, [[0, 1, 2]])
        XCTAssertEqual(out.vertices.first, SIMD3<Float>(5, 5, 5))
    }

    func testClipDropsTriangleCrossingEdge() {
        let crossing = MeshData(vertices: [[0, 0, 0], [0.1, 0, 0], [1, 0, 0]], faces: [[0, 1, 2]])
        XCTAssertTrue(MeshMath.clip(crossing, center: [0, 0, 0], size: 0.5).isEmpty)
    }

    func testAppendOffsetsIndices() {
        var m = MeshData()
        m.append(vertices: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], faces: [[0, 1, 2]])
        m.append(vertices: [[0, 0, 1], [1, 0, 1], [0, 1, 1]], faces: [[0, 1, 2]])
        XCTAssertEqual(m.faces, [[0, 1, 2], [3, 4, 5]])
    }

    func testFormatSize() {
        XCTAssertEqual(MeshMath.formatSize([0.321, 0.184, 0.455]), "32 × 18 × 46 cm")
    }

    func testSizeIsWidthDepthHeight() {
        let m = MeshData(vertices: [[0, 0, 0], [0.3, 0.5, 0.2]], faces: [])
        XCTAssertEqual(MeshMath.size(of: m), SIMD3<Float>(0.3, 0.2, 0.5))
    }

    func testWriteUSDZCreatesFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).usdz")
        try MeshWriter.writeUSDZ(mesh, to: url)
        let bytes = try Data(contentsOf: url)
        XCTAssertGreaterThan(bytes.count, 100)
    }

    func testWriteEmptyThrows() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).usdz")
        XCTAssertThrowsError(try MeshWriter.writeUSDZ(MeshData(), to: url))
    }
}
