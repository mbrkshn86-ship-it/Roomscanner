import CoreGraphics
import simd

/// A top-down floor plan in metres (x = east/west, y = the scan's z axis).
/// Stored as plan.json so the plan and PDF work for single rooms and merged floors alike.
struct PlanGeometry: Codable, Equatable {
    struct Segment: Codable, Equatable {
        var a: SIMD2<Float>
        var b: SIMD2<Float>
        var length: Float { simd_distance(a, b) }
        var mid: SIMD2<Float> { (a + b) / 2 }
    }

    var walls: [Segment]
    var floors: [[SIMD2<Float>]]
    var area: Float

    var allPoints: [SIMD2<Float>] {
        walls.flatMap { [$0.a, $0.b] } + floors.flatMap { $0 }
    }

    /// Returns a function that maps plan metres into `rect`, keeping the aspect ratio and centring it.
    func mapper(into rect: CGRect, padding: CGFloat) -> (SIMD2<Float>) -> CGPoint {
        guard let b = RoomMath.bounds(allPoints) else {
            return { _ in CGPoint(x: rect.midX, y: rect.midY) }
        }
        let size = b.max - b.min
        let w = max(CGFloat(size.x), 0.01), h = max(CGFloat(size.y), 0.01)
        let availW = max(rect.width - 2 * padding, 1), availH = max(rect.height - 2 * padding, 1)
        let scale = min(availW / w, availH / h)
        let ox = rect.minX + (rect.width - w * scale) / 2
        let oy = rect.minY + (rect.height - h * scale) / 2
        return { p in
            CGPoint(x: ox + CGFloat(p.x - b.min.x) * scale,
                    y: oy + CGFloat(p.y - b.min.y) * scale)
        }
    }
}
