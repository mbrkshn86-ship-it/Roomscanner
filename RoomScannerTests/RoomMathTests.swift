import XCTest
import simd
@testable import RoomScanner

final class RoomMathTests: XCTestCase {
    func testSquareArea() {
        let square: [SIMD3<Float>] = [[0, 0, 0], [4, 0, 0], [4, 0, 4], [0, 0, 4]]
        XCTAssertEqual(RoomMath.polygonArea(square), 16, accuracy: 0.001)
    }

    func testDegeneratePolygonAreaIsZero() {
        XCTAssertEqual(RoomMath.polygonArea([[0, 0, 0], [1, 0, 0]]), 0)
        XCTAssertEqual(RoomMath.polygonArea([]), 0)
    }

    func testFormatLength() {
        XCTAssertEqual(RoomMath.formatLength(3.417), "3.42 m")
    }

    func testFormatArea() {
        XCTAssertEqual(RoomMath.formatArea(18.64), "18.6 m²")
    }

    func testFormatAreaZeroIsDash() {
        XCTAssertEqual(RoomMath.formatArea(0), "–")
    }

    func testBoundsEmptyIsNil() {
        XCTAssertNil(RoomMath.bounds([]))
        let b = RoomMath.bounds([[1, 5], [-2, 3]])
        XCTAssertEqual(b?.min, SIMD2<Float>(-2, 3))
        XCTAssertEqual(b?.max, SIMD2<Float>(1, 5))
    }
}
