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

    func testClipCarriesColours() {
        var m = mesh
        m.colors = [[1, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 1], [1, 1, 1], [1, 1, 1]]
        let out = MeshMath.clip(m, center: [0, 0, 0], size: 0.5)
        XCTAssertEqual(out.colors, [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
    }

    func testRemoveSurfaceDropsFlatTableKeepsObject() {
        // A flat table triangle at y = 0 and an upright object triangle.
        let m = MeshData(vertices: [[0, 0, 0], [0.2, 0.005, 0], [0, 0.002, 0.2], [0, 0, 0], [0.1, 0.3, 0], [0.2, 0, 0]],
                         faces: [[0, 1, 2], [3, 4, 5]])
        let out = MeshMath.removeSurface(m, y: 0)
        XCTAssertEqual(out.faces.count, 1)
        XCTAssertEqual(out.vertices.count, 3)
        XCTAssertTrue(out.vertices.contains(SIMD3<Float>(0.1, 0.3, 0)))
    }

    func testColorGridAveragesAndFallsBackToNeighbours() {
        var grid = ColorGrid(cell: 0.01)
        grid.add([1, 0, 0], at: [0.001, 0.001, 0.001])
        grid.add([0, 0, 1], at: [0.002, 0.002, 0.002])
        XCTAssertEqual(grid.color(at: [0.005, 0.005, 0.005]), SIMD3<Float>(0.5, 0, 0.5))
        XCTAssertEqual(grid.color(at: [0.015, 0.005, 0.005]), SIMD3<Float>(0.5, 0, 0.5)) // next cell over
        XCTAssertNil(grid.color(at: [1, 1, 1]))
    }

    func testColorizeGivesGreyToUnseenVertices() {
        var grid = ColorGrid(cell: 0.01)
        grid.add([1, 0, 0], at: [0, 0, 0])
        let out = grid.colorize(MeshData(vertices: [[0, 0, 0], [5, 5, 5]], faces: []))
        XCTAssertEqual(out.colors, [[1, 0, 0], [0.75, 0.75, 0.75]])
    }

    func testYCbCrToRGB() {
        XCTAssertEqual(ColorGrid.rgb(y: 255, cb: 128, cr: 128), SIMD3<Float>(1, 1, 1))
        XCTAssertEqual(ColorGrid.rgb(y: 0, cb: 128, cr: 128), SIMD3<Float>(0, 0, 0))
        let red = ColorGrid.rgb(y: 76, cb: 85, cr: 255)
        XCTAssertGreaterThan(red.x, 0.95)
        XCTAssertLessThan(red.y, 0.05)
    }

    func testOBJHasColoursAndFaces() {
        let m = MeshData(vertices: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], faces: [[0, 1, 2]], colors: [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
        let text = MeshExport.obj(m)
        XCTAssertTrue(text.contains("v 1.00000 0.00000 0.00000 0.00000 1.00000 0.00000"))
        XCTAssertTrue(text.contains("f 1 2 3"))
    }

    func testPLYHeaderAndColours() {
        let m = MeshData(vertices: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], faces: [[0, 1, 2]], colors: [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
        let text = MeshExport.ply(m)
        XCTAssertTrue(text.hasPrefix("ply\nformat ascii 1.0\nelement vertex 3\n"))
        XCTAssertTrue(text.contains("property uchar red"))
        XCTAssertTrue(text.contains("0.00000 0.00000 0.00000 255 0 0"))
        XCTAssertTrue(text.hasSuffix("3 0 1 2\n"))
    }

    func testSTLSize() {
        let data = MeshExport.stl(mesh)
        XCTAssertEqual(data.count, 84 + 50 * 2)
    }

    func testMeshCodableRoundTrip() throws {
        let m = MeshData(vertices: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], faces: [[0, 1, 2]], colors: [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
        let back = try JSONDecoder().decode(MeshData.self, from: JSONEncoder().encode(m))
        XCTAssertEqual(back, m)
    }

    func testPointCloudMergesNearbyDots() {
        var cloud = PointCloud(cell: 0.01)
        cloud.add([0.001, 0.001, 0.001], color: [1, 0, 0])
        cloud.add([0.003, 0.003, 0.003], color: [0, 0, 1])
        cloud.add([0.5, 0.5, 0.5], color: [0, 1, 0])
        XCTAssertEqual(cloud.count, 2)
        let m = cloud.mesh
        XCTAssertTrue(m.isPointCloud)
        XCTAssertTrue(m.hasColors)
        let i = m.vertices.firstIndex { $0.x < 0.1 }!
        XCTAssertEqual(m.vertices[i].x, 0.002, accuracy: 0.0001)
        XCTAssertEqual(m.colors[i], SIMD3<Float>(0.5, 0, 0.5))
    }

    func testPointCloudCap() {
        var cloud = PointCloud(cell: 0.01, maxDots: 2)
        cloud.add([0, 0, 0], color: [1, 1, 1]); cloud.add([1, 0, 0], color: [1, 1, 1]); cloud.add([2, 0, 0], color: [1, 1, 1])
        XCTAssertEqual(cloud.count, 2)
    }

    func testUnprojectCentreAndOffset() {
        // The image centre at 1 m is straight ahead (−z in ARKit camera space).
        XCTAssertEqual(PointCloud.unproject(u: 960, v: 720, depth: 1, fx: 1000, fy: 1000, cx: 960, cy: 720),
                       SIMD3<Float>(0, 0, -1))
        // 100 px right and 100 px down at 2 m → 0.2 m right, 0.2 m below.
        let p = PointCloud.unproject(u: 1060, v: 820, depth: 2, fx: 1000, fy: 1000, cx: 960, cy: 720)
        XCTAssertEqual(p.x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(p.y, -0.2, accuracy: 0.0001)
        XCTAssertEqual(p.z, -2, accuracy: 0.0001)
    }

    func testPointCloudWritesUSDZAndPLY() throws {
        var cloud = PointCloud(cell: 0.01)
        cloud.add([0, 0, 0], color: [1, 0, 0]); cloud.add([0.1, 0, 0], color: [0, 1, 0])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).usdz")
        try MeshWriter.writeUSDZ(cloud.mesh, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(MeshExport.ply(cloud.mesh).contains("element face 0"))
    }
}
