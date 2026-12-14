import SwiftUI

#if targetEnvironment(simulator)
struct PolygonCaptureScreen: View {
    var body: some View {
        UnsupportedView(title: "Not on the simulator", message: "LiDAR scanning needs a real iPhone.")
    }
}
#else
import ARKit
import RealityKit

/// Live LiDAR mesh over the camera, plus a see-through box that marks the object.
final class PolygonCaptureController: ObservableObject {
    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    @Published private(set) var center: SIMD3<Float>?
    @Published var boxSize: Float = 0.4 { didSet { updateBox() } }

    private let anchor = AnchorEntity(world: .zero)
    private let box = ModelEntity(mesh: .generateBox(size: 1),
                                  materials: [SimpleMaterial(color: UIColor.systemTeal.withAlphaComponent(0.25),
                                                             isMetallic: false)])

    static var isSupported: Bool { ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) }

    func start() {
        let config = ARWorldTrackingConfiguration()
        config.sceneReconstruction = .mesh
        arView.session.run(config)
        arView.debugOptions.insert(.showSceneUnderstanding)
        box.isEnabled = false
        if box.parent == nil { anchor.addChild(box) }
        if anchor.scene == nil { arView.scene.addAnchor(anchor) }
    }

    func stop() { arView.session.pause() }

    /// Puts the box where the tap meets a real surface (the object or the table under it).
    func place(at point: CGPoint) {
        guard let hit = arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first else { return }
        let t = hit.worldTransform.columns.3
        center = SIMD3(t.x, t.y, t.z)
        updateBox()
    }

    private func updateBox() {
        guard let center else { return }
        box.position = center
        box.scale = SIMD3(repeating: boxSize)
        box.isEnabled = true
    }

    /// Every LiDAR mesh piece seen so far, in world space.
    func collectMesh() -> MeshData {
        var mesh = MeshData()
        let anchors = arView.session.currentFrame?.anchors.compactMap { $0 as? ARMeshAnchor } ?? []
        for meshAnchor in anchors {
            let geometry = meshAnchor.geometry
            let source = geometry.vertices
            let vertexBase = source.buffer.contents()
            var vertices = [SIMD3<Float>]()
            vertices.reserveCapacity(source.count)
            for i in 0..<source.count {
                let p = vertexBase.advanced(by: source.offset + source.stride * i).assumingMemoryBound(to: Float.self)
                let world = meshAnchor.transform * SIMD4(p[0], p[1], p[2], 1)
                vertices.append(SIMD3(world.x, world.y, world.z))
            }

            let element = geometry.faces
            let faceBase = element.buffer.contents()
            let bytes = element.bytesPerIndex
            var faces = [SIMD3<UInt32>]()
            faces.reserveCapacity(element.count)
            for i in 0..<element.count {
                var tri = SIMD3<UInt32>()
                for k in 0..<3 {
                    let ptr = faceBase.advanced(by: (i * 3 + k) * bytes)
                    tri[k] = bytes == 4
                        ? ptr.assumingMemoryBound(to: UInt32.self).pointee
                        : UInt32(ptr.assumingMemoryBound(to: UInt16.self).pointee)
                }
                faces.append(tri)
            }
            mesh.append(vertices: vertices, faces: faces)
        }
        return mesh
    }
}

private struct PolygonARView: UIViewRepresentable {
    let controller: PolygonCaptureController
    func makeUIView(context: Context) -> ARView { controller.arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

struct PolygonCaptureScreen: View {
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = PolygonCaptureController()
    @State private var result: MeshData?
    @State private var askName = false
    @State private var name = ""
    @State private var errorText: String?

    var body: some View {
        if PolygonCaptureController.isSupported {
            scanner
        } else {
            UnsupportedView(title: "No LiDAR", message: "This iPhone has no LiDAR scanner, so it can't scan polygons.")
        }
    }

    private var scanner: some View {
        ZStack {
            PolygonARView(controller: controller)
                .ignoresSafeArea()
                .gesture(SpatialTapGesture().onEnded { controller.place(at: $0.location) })
            VStack {
                HStack {
                    Button("Cancel") { controller.stop(); dismiss() }
                    Spacer()
                    Button("Done") { finish() }.bold().disabled(controller.center == nil)
                }
                .padding()
                .background(.ultraThinMaterial)
                Spacer()
                VStack(spacing: 10) {
                    Text(controller.center == nil
                         ? "Tap the object to put a box around it."
                         : "Walk slowly around the object until it's covered in mesh, then tap Done.")
                        .font(.callout).multilineTextAlignment(.center)
                    if controller.center != nil {
                        HStack {
                            Text("Box")
                            Slider(value: $controller.boxSize, in: 0.1...1.5)
                            Text("\(Int((controller.boxSize * 100).rounded())) cm").monospacedDigit()
                        }
                    }
                }
                .padding()
                .background(.regularMaterial, in: .rect(cornerRadius: 14))
                .padding()
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .alert("Name this object", isPresented: $askName) {
            TextField("e.g. Vase", text: $name)
            Button("Save") { save() }
            Button("Discard", role: .destructive) { dismiss() }
        }
        .alert("Couldn't save", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func finish() {
        guard let center = controller.center else { return }
        let clipped = MeshMath.clip(controller.collectMesh(), center: center, size: controller.boxSize)
        if clipped.isEmpty {
            errorText = MeshWriterError.empty.localizedDescription + " Walk around the object a bit more, or make the box bigger."
        } else {
            result = clipped
            controller.stop()
            askName = true
        }
    }

    private func save() {
        guard let mesh = result else { return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz")
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            try MeshWriter.writeUSDZ(mesh, to: tmp)
            try store.save(name: name, plan: .none, roomJSON: nil, usdzURL: tmp, isMerged: false,
                           kind: .objectPolygons, size: MeshMath.size(of: mesh))
            dismiss()
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { errorText = message }
        }
    }
}
#endif
