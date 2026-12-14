import ARKit
import RoomPlan
import UIKit

/// One AR session for the whole app run, so rooms scanned one after another share
/// the same coordinates and can be merged into one floor.
enum SharedAR {
    static let session = ARSession()
}

final class CaptureController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    enum State: Equatable { case idle, scanning, processing, finished, failed }

    @Published var state: State = .idle
    @Published var errorText: String?
    private(set) var result: CapturedRoom?
    private var cancelled = false

    lazy var captureView: RoomCaptureView = {
        let view = RoomCaptureView(frame: .zero, arSession: SharedAR.session)
        view.delegate = self
        return view
    }()

    override init() { super.init() }

    // RoomCaptureViewDelegate requires NSCoding; there is nothing to encode.
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) {}

    func start() {
        cancelled = false
        result = nil
        captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        state = .scanning
    }

    func finish() {
        guard state == .scanning else { return }
        state = .processing
        captureView.captureSession.stop(pauseARSession: false)
    }

    func cancel() {
        cancelled = true
        if state == .scanning { captureView.captureSession.stop(pauseARSession: false) }
        state = .idle
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        !cancelled
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            guard !self.cancelled else { return }
            if let error {
                self.errorText = error.localizedDescription
                self.state = .failed
            } else {
                self.result = processedResult
                self.state = .finished
            }
        }
    }
}
