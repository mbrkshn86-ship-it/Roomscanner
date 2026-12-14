import ModelIO
import UIKit

enum Exporter {
    /// File types offered in the share sheet for each kind of scan.
    static func formats(for kind: ScanKind) -> [String] {
        switch kind {
        case .room: return ["usdz", "obj", "pdf"]
        case .objectDots: return ["usdz", "ply", "obj"]
        default: return ["usdz", "obj", "ply", "stl"]
        }
    }

    /// Prepares the files offered in the share sheet. Anything that fails to export is simply left out.
    @MainActor
    static func files(for meta: ScanMeta, store: ScanStore) -> [URL] {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("export-\(meta.id.uuidString)", isDirectory: true)
        try? fm.removeItem(at: dir)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = fileSafe(meta.name)
        let usdz = store.usdzURL(for: meta.id)
        let hasModel = fm.fileExists(atPath: usdz.path)
        let mesh = store.mesh(for: meta.id).map(MeshWriter.centred)
        var urls: [URL] = []

        for ext in formats(for: meta.kind) {
            let target = dir.appendingPathComponent("\(base).\(ext)")
            switch ext {
            case "usdz":
                if hasModel, (try? fm.copyItem(at: usdz, to: target)) != nil { urls.append(target) }
            case "pdf":
                if let plan = store.plan(for: meta.id), let pdf = try? pdfFile(meta: meta, plan: plan, to: target) {
                    urls.append(pdf)
                }
            case "obj" where mesh != nil:
                if (try? MeshExport.obj(mesh!).write(to: target, atomically: true, encoding: .utf8)) != nil { urls.append(target) }
            case "ply" where mesh != nil:
                if (try? MeshExport.ply(mesh!).write(to: target, atomically: true, encoding: .utf8)) != nil { urls.append(target) }
            case "stl" where mesh != nil && !mesh!.isPointCloud:
                if (try? MeshExport.stl(mesh!).write(to: target)) != nil { urls.append(target) }
            case "ply":
                break // PLY is only written from the object's own mesh.
            default:
                if hasModel, let out = try? convert(fromUSDZ: usdz, to: target) { urls.append(out) }
            }
        }
        return urls
    }

    /// Keeps letters (any language), digits, spaces, "-" and "_"; everything else becomes "-".
    static func fileSafe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Room" : cleaned
    }

    /// Converts a .usdz into whatever format the destination's extension names (obj, stl…).
    static func convert(fromUSDZ source: URL, to destination: URL) throws -> URL {
        let asset = MDLAsset(url: source)
        try asset.export(to: destination)
        return destination
    }

    /// A4 page: title, date, floor area, then the plan with wall lengths.
    static func pdfFile(meta: ScanMeta, plan: PlanGeometry, to destination: URL) throws -> URL {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        try renderer.writePDF(to: destination) { ctx in
            ctx.beginPage()
            NSAttributedString(string: meta.name, attributes: [.font: UIFont.boldSystemFont(ofSize: 24)])
                .draw(at: CGPoint(x: 40, y: 40))
            let info = "\(meta.created.formatted(date: .long, time: .shortened))   ·   Floor area: \(RoomMath.formatArea(plan.area))"
            NSAttributedString(string: info, attributes: [.font: UIFont.systemFont(ofSize: 12),
                                                          .foregroundColor: UIColor.darkGray])
                .draw(at: CGPoint(x: 40, y: 76))

            let box = CGRect(x: 40, y: 120, width: 515, height: 660)
            let map = plan.mapper(into: box, padding: 30)

            UIColor.systemBlue.withAlphaComponent(0.08).setFill()
            for poly in plan.floors where poly.count >= 3 {
                let path = UIBezierPath()
                path.move(to: map(poly[0]))
                poly.dropFirst().forEach { path.addLine(to: map($0)) }
                path.close()
                path.fill()
            }

            UIColor.black.setStroke()
            let labelAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9),
                                                             .foregroundColor: UIColor.systemBlue]
            for wall in plan.walls {
                let path = UIBezierPath()
                path.move(to: map(wall.a))
                path.addLine(to: map(wall.b))
                path.lineWidth = 3
                path.lineCapStyle = .round
                path.stroke()
                let label = NSAttributedString(string: RoomMath.formatLength(wall.length), attributes: labelAttrs)
                let m = map(wall.mid), s = label.size()
                label.draw(at: CGPoint(x: m.x - s.width / 2, y: m.y - s.height / 2))
            }

            NSAttributedString(string: "Made with Room Scanner (Apple RoomPlan). Measurements are approximate.",
                               attributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.gray])
                .draw(at: CGPoint(x: 40, y: 805))
        }
        return destination
    }
}
