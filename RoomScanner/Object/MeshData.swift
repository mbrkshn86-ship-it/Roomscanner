import Foundation
import simd

/// A plain triangle mesh in metres (world space). No ARKit here, so it can be unit-tested.
struct MeshData: Equatable {
    var vertices: [SIMD3<Float>] = []
    var faces: [SIMD3<UInt32>] = []

    var isEmpty: Bool { faces.isEmpty }

    /// Adds another mesh piece; its face indices are shifted past the existing vertices.
    mutating func append(vertices newVertices: [SIMD3<Float>], faces newFaces: [SIMD3<UInt32>]) {
        let offset = UInt32(vertices.count)
        vertices.append(contentsOf: newVertices)
        faces.append(contentsOf: newFaces.map { $0 &+ SIMD3(repeating: offset) })
    }
}

enum MeshMath {
    /// Keeps only triangles whose three corners are inside the axis-aligned cube
    /// (`size` metres per side, centred on `center`). Unused vertices are dropped and indices renumbered.
    static func clip(_ mesh: MeshData, center: SIMD3<Float>, size: Float) -> MeshData {
        let half = SIMD3<Float>(repeating: size / 2)
        let lo = center - half, hi = center + half
        func inside(_ p: SIMD3<Float>) -> Bool { all(p .>= lo) && all(p .<= hi) }

        var remap = [UInt32: UInt32]()
        var out = MeshData()
        for face in mesh.faces {
            let idx = [face.x, face.y, face.z]
            guard idx.allSatisfy({ Int($0) < mesh.vertices.count && inside(mesh.vertices[Int($0)]) }) else { continue }
            var newIdx = SIMD3<UInt32>()
            for k in 0..<3 {
                let old = idx[k]
                if let n = remap[old] {
                    newIdx[k] = n
                } else {
                    let n = UInt32(out.vertices.count)
                    remap[old] = n
                    out.vertices.append(mesh.vertices[Int(old)])
                    newIdx[k] = n
                }
            }
            out.faces.append(newIdx)
        }
        return out
    }

    static func bounds(_ pts: [SIMD3<Float>]) -> (min: SIMD3<Float>, max: SIMD3<Float>)? {
        guard var lo = pts.first else { return nil }
        var hi = lo
        for p in pts {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return (lo, hi)
    }

    /// Width × depth × height. `extent` is x, z, y in metres (height is the y axis in ARKit).
    static func size(of mesh: MeshData) -> SIMD3<Float>? {
        guard let b = bounds(mesh.vertices) else { return nil }
        let e = b.max - b.min
        return SIMD3(e.x, e.z, e.y)
    }

    /// "32 × 18 × 46 cm" from a size in metres (width, depth, height).
    static func formatSize(_ s: SIMD3<Float>) -> String {
        let cm = (s * 100).rounded(.toNearestOrAwayFromZero)
        return "\(Int(cm.x)) × \(Int(cm.y)) × \(Int(cm.z)) cm"
    }
}
