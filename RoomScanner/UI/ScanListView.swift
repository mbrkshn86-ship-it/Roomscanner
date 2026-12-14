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

    /// Only single rooms (they keep room.json) can be merged.
    private var mergeable: [UUID] {
        store.scans.filter { selection.contains($0.id) && !$0.isMerged }.map(\.id)
    }

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                ForEach(store.scans) { scan in
                    NavigationLink(value: scan) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(scan.name).font(.headline)
                                if scan.isMerged {
                                    Image(systemName: "square.on.square").foregroundStyle(.secondary)
                                }
                            }
                            Text("\(RoomMath.formatArea(scan.area)) · \(scan.created.formatted(date: .abbreviated, time: .shortened))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") { newName = scan.name; renaming = scan }
                        Button("Delete", systemImage: "trash", role: .destructive) { try? store.delete(scan.id) }
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { store.scans[$0].id }
                    ids.forEach { try? store.delete($0) }
                }
            }
            .overlay {
                if store.scans.isEmpty {
                    ContentUnavailableView("No scans yet", systemImage: "cube.transparent",
                                           description: Text("Tap New scan and walk slowly around the room."))
                }
            }
            .navigationTitle("Room Scanner")
            .navigationDestination(for: ScanMeta.self) { ScanDetailView(meta: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.scans.isEmpty {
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
                        Button("New scan", systemImage: "plus.viewfinder") { showCapture = true }
                    }
                }
            }
            .overlay { if merging { ProgressView("Merging rooms…").padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) } }
            .environment(\.editMode, $editMode)
            .fullScreenCover(isPresented: $showCapture) { CaptureScreen() }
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
