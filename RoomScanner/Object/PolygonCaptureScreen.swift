import SwiftUI

/// The three LiDAR object scan modes.
enum ObjectScanMode {
    case polygons, colours, dots

    var title: String {
        switch self {
        case .polygons: return "LiDAR polygons"
        case .colours: return "Real colours"
        case .dots: return "LiDAR dots"
        }
    }

    var kind: ScanKind {
        switch self {
        case .polygons: return .objectPolygons
        case .colours: return .objectColor
        case .dots: return .objectDots
        }
    }
}

#if targetEnvironment(simulator)
struct PolygonCaptureScreen: View {
    var mode: ObjectScanMode = .polygons
    var body: some View {
        UnsupportedView(title: "Not on the simulator", message: "LiDAR scanning needs a real iPhone.")
    }
}
#else
import ARKit
import RealityKit

/// LiDAR object scanning: the live mesh over the camera, a box standing on the table around the
/// object, and (in Real colours mode) camera colours painted onto the mesh.
final class LiDARObjectController: NSObject, ObservableObject, ARSessionDelegate {
    let mode: ObjectScanMode
    var colorize: Bool { mode != .polygons }
    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)

    /// Point on the table (or floor) under the object; the box stands on it.
    @Published private(set) var base: SIMD3<Float>?
    @Published var boxSize: Float = 0.4 { didSet { updateBox() } }
    @Published var cutSurface = true
    @Published private(set) var capturedTriangles = 0
    @Published private(set) var colouredSpots = 0
    @Published private(set) var dots = 0

    private var grid = ColorGrid()
    private var cloud = PointCloud()
    private var lastUpdate: TimeInterval = 0
    private let anchor = AnchorEntity(world: .zero)
    private let box = ModelEntity(mesh: .generateBox(size: 1),
                                  materials: [SimpleMaterial(color: UIColor.systemTeal.withAlphaComponent(0.2),
                                                             isMetallic: false)])

    var center: SIMD3<Float>? { base.map { $0 + SIMD3(0, boxSize / 2, 0) } }

    static var isSupported: Bool { ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) }

    init(mode: ObjectScanMode) {
        self.mode = mode
        super.init()
    }

    func start() {
        let config = ARWorldTrackingConfiguration()
        config.sceneReconstruction = .mesh
        config.planeDetection = [.horizontal]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        arView.session.delegate = self
        arView.session.run(config)
        arView.debugOptions.insert(.showSceneUnderstanding)
        box.isEnabled = base != nil
        if box.parent == nil { anchor.addChild(box) }
        if anchor.scene == nil { arView.scene.addAnchor(anchor) }
    }

    func stop() { arView.session.pause() }

    /// Tap on the object: the box is centred under the tap and stands on the table below it.
    func place(at point: CGPoint) {
        guard let hit = arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first else { return }
        let t = hit.worldTransform.columns.3
        let p = SIMD3<Float>(t.x, t.y, t.z)
        let surface = surfaceHeight(under: p) ?? (p.y - boxSize / 2)
        base = SIMD3(p.x, surface, p.z)
        grid = ColorGrid()
        cloud = PointCloud()
        updateBox()
    }

    /// Height of the highest detected table/floor plane just under a point.
    private func surfaceHeight(under p: SIMD3<Float>) -> Float? {
        let planes = arView.session.currentFrame?.anchors.compactMap { $0 as? ARPlaneAnchor } ?? []
        return planes
            .filter { $0.alignment == .horizontal }
            .compactMap { plane -> Float? in
                let world = plane.transform * SIMD4(plane.center.x, plane.center.y, plane.center.z, 1)
                let reach = max(plane.planeExtent.width, plane.planeExtent.height) / 2 + 0.3
                let flat = simd_distance(SIMD2(world.x, world.z), SIMD2(p.x, p.z))
                guard world.y <= p.y + 0.02, flat <= reach else { return nil }
                return world.y
            }
            .max()
    }

    private func updateBox() {
        guard let center else { return }
        box.position = center
        box.scale = SIMD3(repeating: boxSize)
        box.isEnabled = true
    }

    // MARK: Live updates

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard base != nil, frame.timestamp - lastUpdate > (mode == .dots ? 0.2 : 0.4) else { return }
        lastUpdate = frame.timestamp
        if mode == .dots {
            collectDots(frame)
            dots = cloud.count
            return
        }
        let mesh = objectMesh(from: frame)
        capturedTriangles = mesh.faces.count
        if colorize {
            sampleColours(frame, at: mesh.vertices)
            colouredSpots = grid.count
        }
    }

    /// The finished object, coloured in Real colours mode.
    func finishedMesh() -> MeshData {
        if mode == .dots { return cloud.mesh }
        guard let frame = arView.session.currentFrame else { return MeshData() }
        let mesh = objectMesh(from: frame)
        return colorize ? grid.colorize(mesh) : mesh
    }

    /// LiDAR mesh inside the box, with the table surface cut away if asked.
    private func objectMesh(from frame: ARFrame) -> MeshData {
        guard let base, let center else { return MeshData() }
        var mesh = MeshMath.clip(worldMesh(frame, near: center), center: center, size: boxSize)
        if cutSurface { mesh = MeshMath.removeSurface(mesh, y: base.y) }
        return mesh
    }

    /// LiDAR mesh pieces near the box, in world space.
    private func worldMesh(_ frame: ARFrame, near center: SIMD3<Float>) -> MeshData {
        var mesh = MeshData()
        for meshAnchor in frame.anchors.compactMap({ $0 as? ARMeshAnchor }) {
            let o = meshAnchor.transform.columns.3
            guard simd_distance(SIMD3(o.x, o.y, o.z), center) < 3 + boxSize else { continue }
            let geometry = meshAnchor.geometry
            let source = geometry.vertices
            let vertexBase = source.buffer.contents()
            var vertices = [SIMD3<Float>]()
            vertices.reserveCapacity(source.count)
            for i in 0..<source.count {
                let p = vertexBase.advanced(by: source.offset + source.stride * i).assumingMemoryBound(to: Float.self)
                let w = meshAnchor.transform * SIMD4(p[0], p[1], p[2], 1)
                vertices.append(SIMD3(w.x, w.y, w.z))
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

    /// Turns the LiDAR depth image into coloured dots inside the box (high-confidence depth only).
    private func collectDots(_ frame: ARFrame) {
        guard let base, let center, let depthData = frame.sceneDepth else { return }
        let depthMap = depthData.depthMap
        let image = frame.capturedImage
        guard CVPixelBufferGetPlaneCount(image) >= 2 else { return }
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        CVPixelBufferLockBaseAddress(image, .readOnly)
        let confidenceMap = depthData.confidenceMap
        if let confidenceMap { CVPixelBufferLockBaseAddress(confidenceMap, .readOnly) }
        defer {
            CVPixelBufferUnlockBaseAddress(depthMap, .readOnly)
            CVPixelBufferUnlockBaseAddress(image, .readOnly)
            if let confidenceMap { CVPixelBufferUnlockBaseAddress(confidenceMap, .readOnly) }
        }
        guard let depthBase = CVPixelBufferGetBaseAddress(depthMap)?.assumingMemoryBound(to: Float32.self),
              let yPlane = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self),
              let cPlane = CVPixelBufferGetBaseAddressOfPlane(image, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let confBase = confidenceMap.flatMap { CVPixelBufferGetBaseAddress($0)?.assumingMemoryBound(to: UInt8.self) }
        let confRow = confidenceMap.map { CVPixelBufferGetBytesPerRow($0) } ?? 0

        let dw = CVPixelBufferGetWidth(depthMap), dh = CVPixelBufferGetHeight(depthMap)
        let dRow = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float32>.size
        let iw = CVPixelBufferGetWidthOfPlane(image, 0), ih = CVPixelBufferGetHeightOfPlane(image, 0)
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(image, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
        let k = frame.camera.intrinsics
        let fx = k[0][0], fy = k[1][1], cx = k[2][0], cy = k[2][1]
        let sx = Float(iw) / Float(dw), sy = Float(ih) / Float(dh)
        let toWorld = frame.camera.transform
        let half = boxSize / 2
        let lo = SIMD3<Float>(center.x - half, base.y + (cutSurface ? 0.008 : -0.01), center.z - half)
        let hi = center + SIMD3(repeating: half)

        for dy in 0..<dh {
            for dx in 0..<dw {
                if let confBase, confBase[dy * confRow + dx] < 2 { continue } // 2 = ARConfidenceLevel.high
                let d = depthBase[dy * dRow + dx]
                guard d > 0.1, d < 2.0 else { continue }
                let u = (Float(dx) + 0.5) * sx, v = (Float(dy) + 0.5) * sy
                let local = PointCloud.unproject(u: u, v: v, depth: d, fx: fx, fy: fy, cx: cx, cy: cy)
                let w4 = toWorld * SIMD4(local.x, local.y, local.z, 1)
                let w = SIMD3(w4.x, w4.y, w4.z)
                guard all(w .>= lo), all(w .<= hi) else { continue }
                let px = min(iw - 1, Int(u)), py = min(ih - 1, Int(v))
                let c = (py / 2) * cRow + (px / 2) * 2
                cloud.add(w, color: ColorGrid.rgb(y: yPlane[py * yRow + px], cb: cPlane[c], cr: cPlane[c + 1]))
            }
        }
    }

    /// Reads the camera colour at each visible vertex. The LiDAR depth image is used to skip
    /// points hidden behind the object, so the back doesn't get the front's colours.
    private func sampleColours(_ frame: ARFrame, at vertices: [SIMD3<Float>]) {
        let camera = frame.camera
        let resolution = camera.imageResolution
        let toCamera = camera.transform.inverse
        let image = frame.capturedImage
        guard CVPixelBufferGetPlaneCount(image) >= 2 else { return }
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let yPlane = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self),
              let cPlane = CVPixelBufferGetBaseAddressOfPlane(image, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(image, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
        let width = CVPixelBufferGetWidthOfPlane(image, 0), height = CVPixelBufferGetHeightOfPlane(image, 0)

        var depth: (base: UnsafeMutablePointer<Float32>, row: Int, w: Int, h: Int)?
        let depthMap = frame.sceneDepth?.depthMap
        if let depthMap {
            CVPixelBufferLockBaseAddress(depthMap, .readOnly)
            if let d = CVPixelBufferGetBaseAddress(depthMap)?.assumingMemoryBound(to: Float32.self) {
                depth = (d, CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float32>.size,
                         CVPixelBufferGetWidth(depthMap), CVPixelBufferGetHeight(depthMap))
            }
        }
        defer { if let depthMap { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) } }

        let step = max(1, vertices.count / 15000)
        for i in stride(from: 0, to: vertices.count, by: step) {
            let v = vertices[i]
            let local = toCamera * SIMD4(v.x, v.y, v.z, 1)
            let distance = -local.z
            guard distance > 0.1, distance < 2.5 else { continue }
            let pt = camera.projectPoint(v, orientation: .landscapeRight, viewportSize: resolution)
            let x = Int(pt.x), y = Int(pt.y)
            guard x >= 0, y >= 0, x < width, y < height else { continue }
            if let depth {
                let dx = min(depth.w - 1, x * depth.w / width), dy = min(depth.h - 1, y * depth.h / height)
                let seen = depth.base[dy * depth.row + dx]
                guard abs(seen - distance) < 0.04 else { continue }
            }
            let luma = yPlane[y * yRow + x]
            let c = (y / 2) * cRow + (x / 2) * 2
            let rgb = ColorGrid.rgb(y: luma, cb: cPlane[c], cr: cPlane[c + 1])
            let ux = Float(x) / Float(width) - 0.5, uy = Float(y) / Float(height) - 0.5
            let weight = max(0.05, 1 - 2 * (ux * ux + uy * uy)) / max(distance, 0.2)
            grid.add(rgb, at: v, weight: weight)
        }
    }
}

private struct LiDARARView: UIViewRepresentable {
    let controller: LiDARObjectController
    func makeUIView(context: Context) -> ARView { controller.arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

struct PolygonCaptureScreen: View {
    var mode: ObjectScanMode = .polygons
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller: LiDARObjectController
    @State private var result: MeshData?
    @State private var askName = false
    @State private var name = ""
    @State private var errorText: String?

    init(mode: ObjectScanMode) {
        self.mode = mode
        _controller = StateObject(wrappedValue: LiDARObjectController(mode: mode))
    }

    var body: some View {
        if LiDARObjectController.isSupported {
            scanner
        } else {
            UnsupportedView(title: "No LiDAR", message: "This iPhone has no LiDAR scanner, so it can't scan objects.")
        }
    }

    private var scanner: some View {
        ZStack {
            LiDARARView(controller: controller)
                .ignoresSafeArea()
                .gesture(SpatialTapGesture().onEnded { controller.place(at: $0.location) })
            VStack {
                HStack {
                    Button("Cancel") { controller.stop(); dismiss() }
                    Spacer()
                    Text(mode.title).font(.headline)
                    Spacer()
                    Button("Done") { finish() }.bold()
                        .disabled(mode == .dots ? controller.dots == 0 : controller.capturedTriangles == 0)
                }
                .padding()
                .background(.ultraThinMaterial)
                Spacer()
                panel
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

    @ViewBuilder
    private var panel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if controller.base == nil {
                Text("1. Move the phone slowly around the table until the mesh covers it.")
                Text("2. Tap the object. A box will stand on the table around it.")
            } else {
                Text("Walk slowly all the way around the object, about 30–60 cm away, until it's covered.")
                    .font(.callout)
                HStack {
                    Text("Box")
                    Slider(value: $controller.boxSize, in: 0.1...1.5)
                    Text("\(Int((controller.boxSize * 100).rounded())) cm").monospacedDigit()
                }
                Toggle("Cut away the table", isOn: $controller.cutSurface)
                HStack {
                    if mode == .dots {
                        Label("\(controller.dots) dots", systemImage: "circle.dotted")
                    } else {
                        Label("\(controller.capturedTriangles) triangles", systemImage: "triangle")
                    }
                    if mode == .colours {
                        Spacer()
                        Label("\(controller.colouredSpots) colour spots", systemImage: "paintpalette")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                Text("Tap the object again to move the box.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }

    private func finish() {
        let mesh = controller.finishedMesh()
        if mesh.hasNothing || (mode != .dots && mesh.isEmpty) {
            errorText = MeshWriterError.empty.localizedDescription + " Walk around the object a bit more, or make the box bigger."
        } else {
            result = mesh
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
                           kind: mode.kind,
                           size: MeshMath.size(of: mesh), mesh: MeshWriter.centred(mesh))
            dismiss()
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { errorText = message }
        }
    }
}
#endif
