import Foundation
import simd

/// Collects camera colours in small 3D cells (1.5 cm), so colours survive while ARKit
/// keeps rebuilding its mesh. Each cell keeps the colour seen most head-on and up close.
struct ColorGrid {
    let cell: Float
    private var cells: [SIMD3<Int32>: (sum: SIMD3<Float>, weight: Float)] = [:]

    init(cell: Float = 0.015) { self.cell = cell }

    var count: Int { cells.count }

    func key(_ p: SIMD3<Float>) -> SIMD3<Int32> {
        SIMD3<Int32>((p / cell).rounded(.down))
    }

    /// Adds one colour sample (0…1) at a world position. `weight` favours good views.
    mutating func add(_ rgb: SIMD3<Float>, at p: SIMD3<Float>, weight: Float = 1) {
        guard weight > 0 else { return }
        let k = key(p)
        let old = cells[k] ?? (SIMD3<Float>(repeating: 0), 0)
        cells[k] = (old.sum + rgb * weight, old.weight + weight)
    }

    /// The averaged colour at a position; looks one cell around if the exact cell is empty.
    func color(at p: SIMD3<Float>) -> SIMD3<Float>? {
        let k = key(p)
        if let c = cells[k], c.weight > 0 { return c.sum / c.weight }
        var sum = SIMD3<Float>(repeating: 0), weight: Float = 0
        for dx: Int32 in -1...1 { for dy: Int32 in -1...1 { for dz: Int32 in -1...1 {
            if let c = cells[k &+ SIMD3(dx, dy, dz)] { sum += c.sum; weight += c.weight }
        } } }
        return weight > 0 ? sum / weight : nil
    }

    /// Gives every vertex its colour; vertices never seen by the camera become light grey.
    func colorize(_ mesh: MeshData) -> MeshData {
        var out = mesh
        out.colors = mesh.vertices.map { color(at: $0) ?? SIMD3<Float>(repeating: 0.75) }
        return out
    }

    /// Full-range BT.601 YCbCr (0…255 each, as in the iPhone camera image) to RGB 0…1.
    static func rgb(y: UInt8, cb: UInt8, cr: UInt8) -> SIMD3<Float> {
        let yf = Float(y), cbf = Float(cb) - 128, crf = Float(cr) - 128
        let rgb = SIMD3<Float>(yf + 1.402 * crf,
                               yf - 0.344136 * cbf - 0.714136 * crf,
                               yf + 1.772 * cbf)
        return simd_clamp(rgb / 255, SIMD3(repeating: 0), SIMD3(repeating: 1))
    }
}
