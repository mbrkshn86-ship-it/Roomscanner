import SwiftUI

/// Shown when this iPhone (or the simulator) can't run a scan mode.
struct UnsupportedView: View {
    let title: String
    let message: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Close") { dismiss() }
        }
    }
}

extension PlanGeometry {
    /// Objects have no floor plan.
    static let none = PlanGeometry(walls: [], floors: [], area: 0)
}
