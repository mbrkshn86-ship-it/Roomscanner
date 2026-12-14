import SwiftUI

struct ScanListView: View {
    @EnvironmentObject private var store: ScanStore
    @State private var showCapture = false
    @State private var selection = Set<UUID>()
    @State private var editMode: EditMode = .inactive
    @State private var renaming: ScanMeta?
    @State private var newName = ""
    @State private var merging = false
    @State private var mergeError: String?
    @State private var showObjects = false
    @State private var askObjectMode = false
    @State private var objectMode: ScanKind?

    private var shown: [ScanMeta] { store.scans.filter { $0.kind.isObject == showObjects } }

    /// Only single rooms (they keep room.json) can be merged.
    private var mergeable: [UUID] {
        store.scans.filter { selection.contains($0.id) && $0.kind == .room && !$0.isMerged }.map(\.id)
    }

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                Picker("Type", selection: $showObjects) {
                    Text("Rooms").tag(false)
                    Text("Objects").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .disabled(editMode.isEditing)

                ForEach(shown) { scan in
                    NavigationLink(value: scan) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(scan.name).font(.headline)
                                if scan.isMerged {
                                    Image(systemName: "square.on.square").foregroundStyle(.secondary)
                                }
                                if scan.kind == .objectPolygons {
                                    Image(systemName: "triangle").foregroundStyle(.secondary)
                                } else if scan.kind == .objectDots {
                                    Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                                } else if scan.kind == .objectColor {
                                    Image(systemName: "paintpalette").foregroundStyle(.secondary)
                                } else if scan.kind == .objectModel {
                                    Image(systemName: "camera.macro").foregroundStyle(.secondary)
                                }
                            }
                            Text("\(detail(scan)) · \(scan.created.formatted(date: .abbreviated, time: .shortened))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") { newName = scan.name; renaming = scan }
                        Button("Delete", systemImage: "trash", role: .destructive) { try? store.delete(scan.id) }
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { shown[$0].id }
                    ids.forEach { try? store.delete($0) }
                }
            }
            .overlay {
                if shown.isEmpty {
                    ContentUnavailableView(showObjects ? "No objects yet" : "No rooms yet",
                                           systemImage: showObjects ? "cube" : "cube.transparent",
                                           description: Text(showObjects
                                               ? "Tap New scan, then choose LiDAR polygons or Real model."
                                               : "Tap New scan and walk slowly around the room."))
                }
            }
            .navigationTitle("Room Scanner")
            .navigationDestination(for: ScanMeta.self) { ScanDetailView(meta: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !showObjects && !shown.isEmpty {
                        Button(editMode.isEditing ? "Done" : "Select") {
                            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                            if !editMode.isEditing { selection = [] }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if editMode.isEditing {
                        Button("Merge (\(mergeable.count))") { merge() }
                            .disabled(mergeable.count < 2 || merging)
                    } else {
                        Button("New scan", systemImage: "plus.viewfinder") {
                            if showObjects { askObjectMode = true } else { showCapture = true }
                        }
                    }
                }
            }
            .overlay { if merging { ProgressView("Merging rooms…").padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) } }
            .environment(\.editMode, $editMode)
            .fullScreenCover(isPresented: $showCapture) { CaptureScreen() }
            .fullScreenCover(item: $objectMode) { mode in
                switch mode {
                case .objectPolygons: PolygonCaptureScreen(mode: .polygons)
                case .objectColor: PolygonCaptureScreen(mode: .colours)
                case .objectDots: PolygonCaptureScreen(mode: .dots)
                default: PhotoCaptureScreen()
                }
            }
            .confirmationDialog("Scan an object", isPresented: $askObjectMode, titleVisibility: .visible) {
                Button("LiDAR dots (most detail)") { objectMode = .objectDots }
                Button("LiDAR polygons") { objectMode = .objectPolygons }
                Button("Real colours") { objectMode = .objectColor }
                if PhotoCaptureScreen.isAvailable {
                    Button("Apple Object Capture") { objectMode = .objectModel }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("LiDAR dots collects coloured points straight from the depth camera. Polygons and Real colours build a surface; they work best on objects from about 20 cm up.")
            }
            .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Save") { if let r = renaming { try? store.rename(r.id, to: newName) } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn't merge", isPresented: Binding(get: { mergeError != nil }, set: { if !$0 { mergeError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(mergeError ?? "")
            }
        }
    }

    private func detail(_ scan: ScanMeta) -> String {
        if scan.kind.isObject { return scan.size.map(MeshMath.formatSize) ?? "Object" }
        return RoomMath.formatArea(scan.area)
    }

    private func merge() {
        let ids = mergeable
        merging = true
        Task {
            do {
                try await MergeService.mergeAndSave(ids: ids, store: store)
                selection = []
                editMode = .inactive
            } catch {
                mergeError = error.localizedDescription
            }
            merging = false
        }
    }
}
