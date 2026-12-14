import Foundation
import SceneKit
import UIKit

enum MeshWriterError: LocalizedError {
    case empty, writeFailed
    var errorDescription: String? {
        switch self {
        case .empty: return "Nothing was scanned inside the box."
        case .writeFailed: return "The 3D file couldn't be saved."
        }
    }
}

enum MeshWriter {
    /// A SceneKit node for the mesh: real vertex colours when it has them, light grey otherwise.
    static func node(for mesh: MeshData) -> SCNNode {
        var sources = [SCNGeometrySource(vertices: mesh.vertices.map { SCNVector3($0.x, $0.y, $0.z) })]
        if mesh.hasColors {
            let rgba = mesh.colors.flatMap { [$0.x, $0.y, $0.z, Float(1)] }
            let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
            sources.append(SCNGeometrySource(data: data, semantic: .color, vectorCount: mesh.colors.count,
                                             usesFloatComponents: true, componentsPerVector: 4,
                                             bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                             dataStride: MemoryLayout<Float>.size * 4))
        }
        let element: SCNGeometryElement
        if mesh.isPointCloud {
            element = SCNGeometryElement(indices: (0..<UInt32(mesh.vertices.count)).map { $0 }, primitiveType: .point)
            element.pointSize = 4
            element.minimumPointScreenSpaceRadius = 1.5
            element.maximumPointScreenSpaceRadius = 6
        } else {
            element = SCNGeometryElement(indices: mesh.faces.flatMap { [$0.x, $0.y, $0.z] }, primitiveType: .triangles)
        }
        let geometry = SCNGeometry(sources: sources, elements: [element])
        let material = SCNMaterial()
        material.diffuse.contents = mesh.hasColors ? UIColor.white : UIColor(white: 0.8, alpha: 1)
        material.lightingModel = mesh.hasColors ? .constant : .blinn
        material.isDoubleSided = true
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    /// The mesh's corners only, drawn as dots (the "Dots" view).
    static func dotsNode(for mesh: MeshData) -> SCNNode {
        var dots = mesh
        dots.faces = []
        return node(for: dots)
    }

    /// Moves the mesh so it stands on the origin (centre in x/z, bottom at y = 0).
    static func centred(_ mesh: MeshData) -> MeshData {
        guard let b = MeshMath.bounds(mesh.vertices) else { return mesh }
        let shift = SIMD3<Float>((b.min.x + b.max.x) / 2, b.min.y, (b.min.z + b.max.z) / 2)
        var out = mesh
        out.vertices = mesh.vertices.map { $0 - shift }
        return out
    }

    /// Writes the mesh as a .usdz file (already centred by the caller or not).
    static func writeUSDZ(_ mesh: MeshData, to url: URL) throws {
        guard !mesh.hasNothing else { throw MeshWriterError.empty }
        let scene = SCNScene()
        scene.rootNode.addChildNode(node(for: centred(mesh)))
        try? FileManager.default.removeItem(at: url)
        guard scene.write(to: url, options: nil, delegate: nil, progressHandler: nil),
              FileManager.default.fileExists(atPath: url.path) else { throw MeshWriterError.writeFailed }
    }
}
