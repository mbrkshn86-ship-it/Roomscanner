import SwiftUI

#if targetEnvironment(simulator)
struct PhotoCaptureScreen: View {
    static var isAvailable: Bool { false }
    var body: some View {
        UnsupportedView(title: "Not on the simulator", message: "Object Capture needs a real iPhone.")
    }
}
#else
import RealityKit
import SceneKit

/// Apple Object Capture: guided photos of the object, then an on-phone textured 3D model.
@MainActor
final class PhotoCaptureModel: ObservableObject {
    enum Phase: Equatable { case capturing, building(Double), naming, failed(String) }

    @Published var session: ObjectCaptureSession?
    @Published var state: ObjectCaptureSession.CaptureState = .initializing
    @Published var passDone = false
    @Published var phase: Phase = .capturing

    private let workDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("capture-\(UUID().uuidString)", isDirectory: true)
    private var imagesDir: URL { workDir.appendingPathComponent("Images", isDirectory: true) }
    private var checkpointDir: URL { workDir.appendingPathComponent("Checkpoints", isDirectory: true) }
    var modelURL: URL { workDir.appendingPathComponent("model.usdz") }

    private var listeners: [Task<Void, Never>] = []
    private var photogrammetry: PhotogrammetrySession?

    func start() {
        guard session == nil, phase == .capturing else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: checkpointDir, withIntermediateDirectories: true)

        let newSession = ObjectCaptureSession()
        var config = ObjectCaptureSession.Configuration()
        config.checkpointDirectory = checkpointDir
        newSession.start(imagesDirectory: imagesDir, configuration: config)
        session = newSession

        listeners.append(Task { [weak self] in
            for await newState in newSession.stateUpdates { self?.handle(newState) }
        })
        listeners.append(Task { [weak self] in
            for await done in newSession.userCompletedScanPassUpdates { self?.passDone = done }
        })
    }

    private func handle(_ newState: ObjectCaptureSession.CaptureState) {
        state = newState
        switch newState {
        case .completed:
            // The capture session must be gone before the model is built, to free memory.
            listeners.forEach { $0.cancel() }
            listeners = []
            session = nil
            Task { await build() }
        case .failed(let error):
            phase = .failed(error.localizedDescription)
        default:
            break
        }
    }

    private func build() async {
        phase = .building(0)
        do {
            guard PhotogrammetrySession.isSupported else {
                throw NSError(domain: "Capture", code: 1, userInfo: [NSLocalizedDescriptionKey:
                    "This iPhone can't build 3D models."])
            }
            var config = PhotogrammetrySession.Configuration()
            config.checkpointDirectory = checkpointDir
            let builder = try PhotogrammetrySession(input: imagesDir, configuration: config)
            photogrammetry = builder
            try builder.process(requests: [.modelFile(url: modelURL, detail: .reduced)])
            for try await output in builder.outputs {
                switch output {
                case .requestProgress(_, let fraction):
                    phase = .building(fraction)
                case .requestError(_, let error):
                    throw error
                case .processingCancelled:
                    throw CancellationError()
                default:
                    break
                }
            }
            guard FileManager.default.fileExists(atPath: modelURL.path) else {
                throw NSError(domain: "Capture", code: 2, userInfo: [NSLocalizedDescriptionKey:
                    "The model couldn't be built. Try again with more light and a plain background."])
            }
            phase = .naming
        } catch is CancellationError {
            // Cancelled by the user: nothing to report.
        } catch {
            phase = .failed(error.localizedDescription)
        }
        photogrammetry = nil
    }

    /// Width × depth × height of the finished model, in metres.
    func modelSize() -> SIMD3<Float>? {
        guard let scene = try? SCNScene(url: modelURL, options: nil) else { return nil }
        let (lo, hi) = scene.rootNode.boundingBox
        let size = SIMD3<Float>(Float(hi.x - lo.x), Float(hi.z - lo.z), Float(hi.y - lo.y))
        return size == .zero ? nil : size
    }

    func cancel() {
        session?.cancel()
        photogrammetry?.cancel()
        listeners.forEach { $0.cancel() }
        cleanup()
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: workDir)
    }
}

struct PhotoCaptureScreen: View {
    /// Apple turns Object Capture off on some phones and iOS versions; only offer it where it's on.
    static var isAvailable: Bool { ObjectCaptureSession.isSupported }

    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = PhotoCaptureModel()
    @State private var askName = false
    @State private var name = ""

    var body: some View {
        if ObjectCaptureSession.isSupported {
            capture
        } else {
            UnsupportedView(title: "Not supported",
                            message: "Real model scanning needs an iPhone with LiDAR on iOS 17 or later.")
        }
    }

    private var capture: some View {
        ZStack {
            if let session = model.session {
                ObjectCaptureView(session: session).ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
            VStack {
                HStack {
                    Button("Cancel") { model.cancel(); dismiss() }
                    Spacer()
                }
                .padding()
                .background(.ultraThinMaterial)
                Spacer()
                controls
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial, in: .rect(cornerRadius: 14))
                    .padding()
            }
        }
        .onAppear { model.start() }
        .onChange(of: model.phase) { _, phase in
            if phase == .naming { askName = true }
        }
        .alert("Name this object", isPresented: $askName) {
            TextField("e.g. Vase", text: $name)
            Button("Save") { save() }
            Button("Discard", role: .destructive) { model.cleanup(); dismiss() }
        }
        .alert("Scan failed", isPresented: Binding(get: { failure != nil }, set: { if !$0 { model.cleanup(); dismiss() } })) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var failure: String? {
        if case .failed(let message) = model.phase { return message }
        return nil
    }

    @ViewBuilder
    private var controls: some View {
        switch model.phase {
        case .building(let fraction):
            VStack(spacing: 8) {
                ProgressView(value: fraction)
                Text("Building your 3D model… \(Int(fraction * 100))%").font(.callout)
                Text("Keep the app open. This can take a few minutes.").font(.caption).foregroundStyle(.secondary)
            }
        case .capturing:
            captureControls
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var captureControls: some View {
        switch model.state {
        case .ready:
            VStack(spacing: 8) {
                Text("Put the object on a table and point the camera at it.").font(.callout)
                Button("Continue") { _ = model.session?.startDetecting() }.buttonStyle(.borderedProminent)
            }
        case .detecting:
            VStack(spacing: 8) {
                Text("Adjust the box so it fits the object.").font(.callout)
                Button("Start capture") { model.session?.startCapturing() }.buttonStyle(.borderedProminent)
            }
        case .capturing:
            if model.passDone {
                VStack(spacing: 8) {
                    Text("Round done! Flip the object and do another round for the bottom, or finish.").font(.callout)
                    HStack {
                        Button("Another round") { model.session?.beginNewScanPass() }.buttonStyle(.bordered)
                        Button("Finish") { model.session?.finish() }.buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Text("Walk slowly around the object until the ring is full.").font(.callout)
            }
        case .finishing:
            ProgressView("Finishing…")
        default:
            ProgressView()
        }
    }

    private func save() {
        do {
            try store.save(name: name, plan: .none, roomJSON: nil, usdzURL: model.modelURL, isMerged: false,
                           kind: .objectModel, size: model.modelSize())
            model.cleanup()
            dismiss()
        } catch {
            model.phase = .failed(error.localizedDescription)
        }
    }
}
#endif
