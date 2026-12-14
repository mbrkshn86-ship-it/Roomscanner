import SceneKit
import SwiftUI

struct ScanDetailView: View {
    let meta: ScanMeta
    @EnvironmentObject private var store: ScanStore
    @State private var tab = 0
    @State private var shareURLs: [URL] = []

    var body: some View {
        VStack(spacing: 8) {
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
            loaded = true
        }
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
