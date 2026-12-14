import Foundation
import simd

/// Builds a coloured point cloud from many LiDAR depth frames. Points closer than `cell`
/// (5 mm by default) are merged into one averaged dot, so walking around twice doesn't double them.
struct PointCloud {
    let cell: Float
    let maxDots: Int
    private var cells: [SIMD3<Int32>: (pos: SIMD3<Float>, color: SIMD3<Float>, n: Float)] = [:]

    init(cell: Float = 0.005, maxDots: Int = 400_000) {
        self.cell = cell
        self.maxDots = maxDots
    }

    var count: Int { cells.count }

    mutating func add(_ p: SIMD3<Float>, color: SIMD3<Float>) {
        let k = SIMD3<Int32>((p / cell).rounded(.down))
        if let old = cells[k] {
            cells[k] = (old.pos + p, old.color + color, old.n + 1)
        } else if cells.count < maxDots {
            cells[k] = (p, color, 1)
        }
    }

    /// The dots as a mesh with no faces: one vertex and one colour per dot.
    var mesh: MeshData {
        var m = MeshData()
        m.vertices.reserveCapacity(cells.count)
        m.colors.reserveCapacity(cells.count)
        for c in cells.values {
            m.vertices.append(c.pos / c.n)
            m.colors.append(c.color / c.n)
        }
        return m
    }

    /// Camera-space point for a depth pixel. (u, v) are pixel coordinates in the camera image,
    /// `depth` metres along the view direction, fx/fy/cx/cy the camera intrinsics.
    /// Returned in ARKit camera space: x right, y up, looking down −z.
    static func unproject(u: Float, v: Float, depth: Float,
                          fx: Float, fy: Float, cx: Float, cy: Float) -> SIMD3<Float> {
        SIMD3((u - cx) * depth / fx, -(v - cy) * depth / fy, -depth)
    }
}
