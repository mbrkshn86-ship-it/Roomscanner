import Foundation
import simd

/// Pure geometry and formatting helpers. No RoomPlan here, so it can be unit-tested.
enum RoomMath {
    /// Area of a flat polygon given as 3D points (Newell's method). Fewer than 3 points gives 0.
    static func polygonArea(_ pts: [SIMD3<Float>]) -> Float {
        guard pts.count >= 3 else { return 0 }
        var normal = SIMD3<Float>(repeating: 0)
        for i in 0..<pts.count {
            normal += simd_cross(pts[i], pts[(i + 1) % pts.count])
        }
        return simd_length(normal) / 2
    }

    /// "3.42 m" — always a dot, whatever the phone's language.
    static func formatLength(_ meters: Float) -> String {
        String(format: "%.2f m", Double(meters))
    }

    /// "18.6 m²", or "–" when there is no measured floor.
    static func formatArea(_ squareMeters: Float) -> String {
        guard squareMeters > 0 else { return "–" }
        return String(format: "%.1f m²", Double(squareMeters))
    }

    static func bounds(_ pts: [SIMD2<Float>]) -> (min: SIMD2<Float>, max: SIMD2<Float>)? {
        guard var lo = pts.first else { return nil }
        var hi = lo
        for p in pts {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return (lo, hi)
    }
}
