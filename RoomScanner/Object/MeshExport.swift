import Foundation
import simd

/// Writes meshes in plain formats, with vertex colours where the format allows.
enum MeshExport {
    /// OBJ with "v x y z r g b" lines (vertex colours are read by Blender, MeshLab and most viewers).
    static func obj(_ mesh: MeshData) -> String {
        var out = "# Room Scanner object\n"
        out.reserveCapacity(mesh.vertices.count * 48 + mesh.faces.count * 24)
        for (i, v) in mesh.vertices.enumerated() {
            out += "v \(fmt(v.x)) \(fmt(v.y)) \(fmt(v.z))"
            if mesh.hasColors {
                let c = mesh.colors[i]
                out += " \(fmt(c.x)) \(fmt(c.y)) \(fmt(c.z))"
            }
            out += "\n"
        }
        for f in mesh.faces { out += "f \(f.x + 1) \(f.y + 1) \(f.z + 1)\n" }
        return out
    }

    /// ASCII PLY with 8-bit vertex colours (opens in MeshLab, CloudCompare and Blender).
    static func ply(_ mesh: MeshData) -> String {
        var out = "ply\nformat ascii 1.0\nelement vertex \(mesh.vertices.count)\n"
        out += "property float x\nproperty float y\nproperty float z\n"
        if mesh.hasColors { out += "property uchar red\nproperty uchar green\nproperty uchar blue\n" }
        out += "element face \(mesh.faces.count)\nproperty list uchar int vertex_indices\nend_header\n"
        for (i, v) in mesh.vertices.enumerated() {
            out += "\(fmt(v.x)) \(fmt(v.y)) \(fmt(v.z))"
            if mesh.hasColors {
                let c = simd_clamp(mesh.colors[i], SIMD3(repeating: 0), SIMD3(repeating: 1)) * 255
                out += " \(Int(c.x.rounded())) \(Int(c.y.rounded())) \(Int(c.z.rounded()))"
            }
            out += "\n"
        }
        for f in mesh.faces { out += "3 \(f.x) \(f.y) \(f.z)\n" }
        return out
    }

    /// Binary STL (for 3D printing; STL has no colours). Units are millimetres, as slicers expect.
    static func stl(_ mesh: MeshData) -> Data {
        var data = Data(count: 80)
        appendUInt32(&data, UInt32(mesh.faces.count))
        for f in mesh.faces {
            let a = mesh.vertices[Int(f.x)] * 1000, b = mesh.vertices[Int(f.y)] * 1000, c = mesh.vertices[Int(f.z)] * 1000
            let n = simd_normalize(simd_cross(b - a, c - a))
            for v in [n.x.isNaN ? SIMD3<Float>(0, 0, 0) : n, a, b, c] {
                appendFloat(&data, v.x); appendFloat(&data, v.y); appendFloat(&data, v.z)
            }
            data.append(contentsOf: [0, 0])
        }
        return data
    }

    private static func fmt(_ f: Float) -> String { String(format: "%.5f", Double(f)) }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }

    private static func appendFloat(_ data: inout Data, _ value: Float) {
        withUnsafeBytes(of: value.bitPattern.littleEndian) { data.append(contentsOf: $0) }
    }
}
