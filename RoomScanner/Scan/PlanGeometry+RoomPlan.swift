import RoomPlan
import simd

extension PlanGeometry {
    /// Builds a top-down plan from RoomPlan surfaces (works for CapturedRoom and CapturedStructure).
    init(walls: [CapturedRoom.Surface], floors: [CapturedRoom.Surface]) {
        let segments: [Segment] = walls.map { wall in
            let t = wall.transform
            let centre = SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            let along = SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z) * (wall.dimensions.x / 2)
            return Segment(a: SIMD2(centre.x - along.x, centre.z - along.z),
                           b: SIMD2(centre.x + along.x, centre.z + along.z))
        }
        let polygons: [[SIMD2<Float>]] = floors.map { floor in
            floor.polygonCorners.map { p in
                let w = floor.transform * SIMD4(p.x, p.y, p.z, 1)
                return SIMD2(w.x, w.z)
            }
        }
        let area = floors.reduce(Float(0)) { $0 + RoomMath.polygonArea($1.polygonCorners) }
        self.init(walls: segments, floors: polygons, area: area)
    }
}
