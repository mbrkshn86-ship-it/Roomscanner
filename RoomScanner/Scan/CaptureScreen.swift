import RoomPlan
import SwiftUI

struct CaptureView: UIViewRepresentable {
    let controller: CaptureController
    func makeUIView(context: Context) -> RoomCaptureView { controller.captureView }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct CaptureScreen: View {
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = CaptureController()
    @State private var askName = false
    @State private var name = ""
    @State private var saveError: String?

    var body: some View {
        if RoomCaptureSession.isSupported {
            scanner
        } else {
            ContentUnavailableView {
                Label("No LiDAR", systemImage: "exclamationmark.triangle")
            } description: {
                Text("This iPhone has no LiDAR scanner, so it can't scan rooms.")
            } actions: {
                Button("Close") { dismiss() }
            }
        }
    }

    private var scanner: some View {
        ZStack {
            CaptureView(controller: controller).ignoresSafeArea()
            VStack {
                HStack {
                    Button("Cancel") { controller.cancel(); dismiss() }
                    Spacer()
                    if controller.state == .scanning {
                        Button("Done") { controller.finish() }.bold()
                    }
                }
                .padding()
                .background(.ultraThinMaterial)
                Spacer()
                if controller.state == .processing {
                    ProgressView("Building your room…")
                        .padding().background(.regularMaterial, in: .rect(cornerRadius: 12))
                        .padding(.bottom, 60)
                }
            }
        }
        .onAppear { controller.start() }
        .onChange(of: controller.state) { _, state in
            if state == .finished { askName = true }
        }
        .alert("Name this room", isPresented: $askName) {
            TextField("e.g. Salon", text: $name)
            Button("Save") { save() }
            Button("Discard", role: .destructive) { dismiss() }
        }
        .alert("Scan failed", isPresented: Binding(get: { controller.state == .failed || saveError != nil },
                                                    set: { if !$0 { saveError = nil; controller.state = .idle } })) {
            Button("Close") { dismiss() }
        } message: {
            Text(saveError ?? controller.errorText ?? "Try again with more light and move slowly.")
        }
    }

    private func save() {
        guard let room = controller.result else { return }
        do {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz")
            defer { try? FileManager.default.removeItem(at: tmp) }
            try room.export(to: tmp, exportOptions: .parametric)
            let json = try JSONEncoder().encode(room)
            let plan = PlanGeometry(walls: room.walls, floors: room.floors)
            try store.save(name: name, plan: plan, roomJSON: json, usdzURL: tmp, isMerged: false)
            dismiss()
        } catch {
            // Wait for the name alert to finish closing, or this alert would be swallowed.
            let message = error.localizedDescription
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { saveError = message }
        }
    }
}
