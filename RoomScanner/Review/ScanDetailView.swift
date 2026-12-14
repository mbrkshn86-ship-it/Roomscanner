import SceneKit
import SwiftUI

struct ScanDetailView: View {
    let meta: ScanMeta
    @EnvironmentObject private var store: ScanStore
    @State private var tab = 0
    @State private var shareURLs: [URL] = []

    @State private var wireframe = false
    @State private var style: MeshStyle = .solid

    var body: some View {
        VStack(spacing: 8) {
            if meta.kind.isObject {
                HStack {
                    if let size = meta.size {
                        Label(MeshMath.formatSize(size), systemImage: "ruler").font(.subheadline)
                    }
                    Spacer()
                    if store.mesh(for: meta.id) == nil {
                        Toggle("Wireframe", isOn: $wireframe).fixedSize()
                    }
                }
                .padding(.horizontal)
                if let mesh = store.mesh(for: meta.id) {
                    if !mesh.isPointCloud {
                        Picker("Style", selection: $style) {
                            ForEach(MeshStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                    }
                    MeshView(mesh: mesh, style: mesh.isPointCloud ? .dots : style)
                } else {
                    ModelView(url: store.usdzURL(for: meta.id), wireframe: wireframe)
                }
            } else {
                Picker("View", selection: $tab) {
                    Text("3D").tag(0)
                    Text("Plan").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if tab == 0 {
                    ModelView(url: store.usdzURL(for: meta.id))
                } else if let plan = store.plan(for: meta.id) {
                    FloorPlanView(plan: plan)
                } else {
                    ContentUnavailableView("No floor plan", systemImage: "square.dashed")
                }
            }
        }
        .navigationTitle(meta.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !shareURLs.isEmpty {
                ShareLink(items: shareURLs) { Label("Export", systemImage: "square.and.arrow.up") }
            }
        }
        .task { shareURLs = Exporter.files(for: meta, store: store) }
    }
}

struct ModelView: View {
    let url: URL
    var wireframe = false
    @State private var scene: SCNScene?
    @State private var loaded = false

    var body: some View {
        Group {
            if let scene {
                SceneView(scene: scene, options: [.allowsCameraControl, .autoenablesDefaultLighting])
            } else if loaded {
                ContentUnavailableView("No 3D model", systemImage: "cube")
            } else {
                ProgressView()
            }
        }
        .task {
            scene = try? SCNScene(url: url, options: nil)
            applyWireframe()
            loaded = true
        }
        .onChange(of: wireframe) { _, _ in applyWireframe() }
    }

    /// Shows the mesh as polygon edges (lines) or as solid surfaces.
    private func applyWireframe() {
        scene?.rootNode.enumerateHierarchy { node, _ in
            node.geometry?.materials.forEach { $0.fillMode = wireframe ? .lines : .fill }
        }
    }
}

/// Shows a LiDAR object straight from its saved mesh, so its colours always appear.
enum MeshStyle: String, CaseIterable {
    case solid = "Solid", wireframe = "Wireframe", dots = "Dots"
}

struct MeshView: View {
    let mesh: MeshData
    var style: MeshStyle = .solid
    @State private var scene: SCNScene?
    @State private var solidNode: SCNNode?
    @State private var dotsNode: SCNNode?

    var body: some View {
        Group {
            if let scene {
                SceneView(scene: scene, options: [.allowsCameraControl, .autoenablesDefaultLighting])
            } else {
                ProgressView()
            }
        }
        .task {
            let centred = MeshWriter.centred(mesh)
            let s = SCNScene()
            let solid = MeshWriter.node(for: centred)
            let dots = MeshWriter.dotsNode(for: centred)
            s.rootNode.addChildNode(solid)
            s.rootNode.addChildNode(dots)
            solidNode = solid
            dotsNode = dots
            scene = s
            apply()
        }
        .onChange(of: style) { _, _ in apply() }
    }

    /// Solid surfaces, polygon edges, or just the corner dots.
    private func apply() {
        solidNode?.isHidden = style == .dots && !mesh.isPointCloud
        dotsNode?.isHidden = style != .dots || mesh.isPointCloud
        solidNode?.geometry?.materials.forEach { $0.fillMode = style == .wireframe ? .lines : .fill }
    }
}

struct FloorPlanView: View {
    let plan: PlanGeometry

    var body: some View {
        VStack(alignment: .leading) {
            Text("Floor area: \(RoomMath.formatArea(plan.area))")
                .font(.headline).padding(.horizontal)
            Canvas { ctx, size in
                let map = plan.mapper(into: CGRect(origin: .zero, size: size), padding: 36)
                for poly in plan.floors where poly.count >= 3 {
                    var path = Path()
                    path.addLines(poly.map(map))
                    path.closeSubpath()
                    ctx.fill(path, with: .color(.blue.opacity(0.08)))
                }
                for wall in plan.walls {
                    var path = Path()
                    path.move(to: map(wall.a))
                    path.addLine(to: map(wall.b))
                    ctx.stroke(path, with: .color(.primary), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    ctx.draw(Text(RoomMath.formatLength(wall.length)).font(.caption2).foregroundStyle(.blue),
                             at: map(wall.mid))
                }
            }
        }
    }
}
