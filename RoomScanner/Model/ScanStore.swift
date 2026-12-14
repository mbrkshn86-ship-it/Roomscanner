import Foundation

enum ScanKind: String, Codable, Hashable {
    case room, objectPolygons, objectColor, objectDots, objectModel
    var isObject: Bool { self != .room }
}

extension ScanKind: Identifiable {
    var id: String { rawValue }
}

struct ScanMeta: Codable, Identifiable, Equatable, Hashable {
    let id: UUID
    var name: String
    let created: Date
    var area: Float
    var isMerged: Bool
    var kind: ScanKind = .room
    /// Object size in metres (width, depth, height); nil for rooms.
    var size: SIMD3<Float>? = nil

    init(id: UUID, name: String, created: Date, area: Float, isMerged: Bool,
         kind: ScanKind = .room, size: SIMD3<Float>? = nil) {
        self.id = id; self.name = name; self.created = created
        self.area = area; self.isMerged = isMerged; self.kind = kind; self.size = size
    }

    private enum CodingKeys: String, CodingKey { case id, name, created, area, isMerged, kind, size }

    // Scans saved before objects existed have no kind or size: they are rooms.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        created = try c.decode(Date.self, forKey: .created)
        area = try c.decode(Float.self, forKey: .area)
        isMerged = try c.decode(Bool.self, forKey: .isMerged)
        kind = try c.decodeIfPresent(ScanKind.self, forKey: .kind) ?? .room
        size = try c.decodeIfPresent(SIMD3<Float>.self, forKey: .size)
    }
}

/// One folder per scan under Documents/Scans/<uuid>/:
/// meta.json, plan.json, room.json (single rooms only, used for merging), model.usdz.
@MainActor
final class ScanStore: ObservableObject {
    @Published private(set) var scans: [ScanMeta] = []
    let root: URL
    private let fm = FileManager.default

    init(root: URL) {
        self.root = root
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    static func defaultRoot() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Scans", isDirectory: true)
    }

    func folder(for id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func usdzURL(for id: UUID) -> URL { folder(for: id).appendingPathComponent("model.usdz") }
    private func metaURL(_ id: UUID) -> URL { folder(for: id).appendingPathComponent("meta.json") }
    private func planURL(_ id: UUID) -> URL { folder(for: id).appendingPathComponent("plan.json") }
    private func roomURL(_ id: UUID) -> URL { folder(for: id).appendingPathComponent("room.json") }
    private func meshURL(_ id: UUID) -> URL { folder(for: id).appendingPathComponent("mesh.json") }

    /// The object's own mesh (with colours), saved for LiDAR object scans.
    func mesh(for id: UUID) -> MeshData? {
        guard let data = try? Data(contentsOf: meshURL(id)) else { return nil }
        return try? JSONDecoder().decode(MeshData.self, from: data)
    }

    func plan(for id: UUID) -> PlanGeometry? {
        guard let data = try? Data(contentsOf: planURL(id)) else { return nil }
        return try? JSONDecoder().decode(PlanGeometry.self, from: data)
    }

    func roomData(for id: UUID) -> Data? { try? Data(contentsOf: roomURL(id)) }

    func hasModel(_ id: UUID) -> Bool { fm.fileExists(atPath: usdzURL(for: id).path) }

    /// Reads every folder; folders with a missing or broken meta.json are skipped, never fatal.
    func reload() {
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        scans = dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("meta.json")) else { return nil }
            return try? JSONDecoder().decode(ScanMeta.self, from: data)
        }
        .sorted { $0.created > $1.created }
    }

    @discardableResult
    func save(name: String, plan: PlanGeometry, roomJSON: Data?, usdzURL source: URL?, isMerged: Bool,
              kind: ScanKind = .room, size: SIMD3<Float>? = nil, mesh: MeshData? = nil) throws -> ScanMeta {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let meta = ScanMeta(id: UUID(),
                            name: trimmed.isEmpty ? "\(kind.isObject ? "Object" : "Room") \(scans.filter { $0.kind.isObject == kind.isObject }.count + 1)" : trimmed,
                            created: Date(),
                            area: plan.area,
                            isMerged: isMerged,
                            kind: kind,
                            size: size)
        let dir = folder(for: meta.id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            try JSONEncoder().encode(plan).write(to: planURL(meta.id), options: .atomic)
            if let roomJSON { try roomJSON.write(to: roomURL(meta.id), options: .atomic) }
            if let mesh { try JSONEncoder().encode(mesh).write(to: meshURL(meta.id), options: .atomic) }
            if let source { try fm.copyItem(at: source, to: usdzURL(for: meta.id)) }
            // meta.json goes last: a folder without it is an unfinished save and is ignored.
            try JSONEncoder().encode(meta).write(to: metaURL(meta.id), options: .atomic)
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
        reload()
        return meta
    }

    func rename(_ id: UUID, to newName: String) throws {
        guard var meta = scans.first(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        meta.name = trimmed
        try JSONEncoder().encode(meta).write(to: metaURL(id), options: .atomic)
        reload()
    }

    func delete(_ id: UUID) throws {
        try fm.removeItem(at: folder(for: id))
        reload()
    }
}
