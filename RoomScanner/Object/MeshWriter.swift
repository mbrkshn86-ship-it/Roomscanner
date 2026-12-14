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
    /// A SceneKit node for the mesh, light grey, both sides visible.
    static func node(for mesh: MeshData) -> SCNNode {
        let source = SCNGeometrySource(vertices: mesh.vertices.map { SCNVector3($0.x, $0.y, $0.z) })
        let indices = mesh.faces.flatMap { [$0.x, $0.y, $0.z] }
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [source], elements: [element])
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.8, alpha: 1)
        material.isDoubleSided = true
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    /// Writes the mesh as a .usdz file. The mesh is moved so its centre sits at the origin.
    static func writeUSDZ(_ mesh: MeshData, to url: URL) throws {
        guard !mesh.isEmpty, let b = MeshMath.bounds(mesh.vertices) else { throw MeshWriterError.empty }
        let centre = (b.min + b.max) / 2
        var centred = mesh
        centred.vertices = mesh.vertices.map { $0 - SIMD3(centre.x, b.min.y, centre.z) }
        let scene = SCNScene()
        scene.rootNode.addChildNode(node(for: centred))
        try? FileManager.default.removeItem(at: url)
        guard scene.write(to: url, options: nil, delegate: nil, progressHandler: nil),
              FileManager.default.fileExists(atPath: url.path) else { throw MeshWriterError.writeFailed }
    }
}
