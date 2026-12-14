import Foundation
import RoomPlan

enum MergeError: LocalizedError {
    case needTwoRooms
    case missingRoomData(String)

    var errorDescription: String? {
        switch self {
        case .needTwoRooms:
            return "Pick at least two single rooms to merge."
        case .missingRoomData(let name):
            return "\"\(name)\" can't be merged because its scan data is missing."
        }
    }
}

enum MergeService {
    /// Merges single rooms into one floor and saves it as a new scan. The originals are kept.
    @MainActor
    static func mergeAndSave(ids: [UUID], store: ScanStore) async throws {
        guard ids.count >= 2 else { throw MergeError.needTwoRooms }
        let rooms: [CapturedRoom] = try ids.map { id in
            let name = store.scans.first { $0.id == id }?.name ?? "Room"
            guard let data = store.roomData(for: id) else { throw MergeError.missingRoomData(name) }
            return try JSONDecoder().decode(CapturedRoom.self, from: data)
        }

        let builder = StructureBuilder(options: [.beautifyObjects])
        let structure: CapturedStructure
        do {
            structure = try await builder.capturedStructure(from: rooms)
        } catch {
            throw NSError(domain: "Merge", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "RoomPlan couldn't line these rooms up. Rooms merge best when you scan them one after another without closing the app."])
        }

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try structure.export(to: tmp, exportOptions: .parametric)

        let names = ids.compactMap { id in store.scans.first { $0.id == id }?.name }.joined(separator: " + ")
        let plan = PlanGeometry(walls: structure.walls, floors: structure.floors)
        try store.save(name: names, plan: plan, roomJSON: nil, usdzURL: tmp, isMerged: true)
    }
}
