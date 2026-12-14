import SwiftUI

@main
struct RoomScannerApp: App {
    @StateObject private var store = ScanStore(root: ScanStore.defaultRoot())

    var body: some Scene {
        WindowGroup {
            ScanListView()
                .environmentObject(store)
        }
    }
}
