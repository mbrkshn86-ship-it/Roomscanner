# Room Scanner Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a free SwiftUI iPhone app that scans rooms with RoomPlan, saves them, merges them, and exports USDZ/OBJ/PDF, built as an unsigned .ipa on GitHub Actions.

**Architecture:** SwiftUI app with a small file-backed store (one folder per scan holding `room.json` (Codable CapturedRoom), `model.usdz`, `meta.json`). The pure math (area, lengths, plan bounds) lives in `RoomMath` and is unit-tested on the iOS Simulator in CI. RoomPlan-dependent screens are verified on the phone.

**Tech Stack:** Swift 5.9+, SwiftUI, RoomPlan, SceneKit, ModelIO, UIKit PDF renderer, XcodeGen, GitHub Actions `macos-15`.

**Spec:** `docs/superpowers/specs/2026-12-14-room-scanner-design.md`

## Global Constraints
- iOS deployment target 17.0. iPhone only.
- Bundle id `com.mehmetburak.roomscanner`, display name `Room Scanner`.
- Units are metric: lengths in m with 2 decimals ("3.42 m"), area in m² with 1 decimal ("18.6 m²").
- No network, no accounts. All data goes in the app's Documents/Scans folder.
- The CI build uses `CODE_SIGNING_ALLOWED=NO`. The artifact is `RoomScanner.ipa` (Payload/RoomScanner.app zipped).

## Review Focus
1. Device without LiDAR or a scan that's cancelled midway → app shows a message and saves nothing, with no crash (Task 4, `RoomCaptureSession.isSupported` guard + cancel path).
2. Empty or duplicate scan name → empty becomes "Room N"; duplicates are allowed because folders are keyed by UUID (Task 2 test `testEmptyNameDefaults`).
3. Room with no floor polygon or fewer than 3 points → area shows "–" and doesn't crash (Task 1 test `testDegeneratePolygonAreaIsZero`).
4. Merge fails (StructureBuilder throws, rooms don't overlap) → alert explains it and the originals are kept (Task 6).
5. App reinstalled after the 7-day expiry → scans in Documents still load. A corrupt or partial folder is skipped, not fatal (Task 2 test `testCorruptFolderSkipped`).

---

### Task 1: Project skeleton, CI, and RoomMath
**Files:** Create `project.yml`, `.github/workflows/build.yml`, `RoomScanner/App/RoomScannerApp.swift`, `RoomScanner/Model/RoomMath.swift`, `RoomScannerTests/RoomMathTests.swift`, `RoomScanner/Info.plist` keys (NSCameraUsageDescription) through project.yml.
**Interfaces → Produces:**
- `enum RoomMath { static func polygonArea(_ pts: [SIMD2<Float>]) -> Float; static func formatLength(_ m: Float) -> String; static func formatArea(_ m2: Float) -> String; static func bounds(_ pts: [SIMD2<Float>]) -> (min: SIMD2<Float>, max: SIMD2<Float>)? }`
- [ ] Tests: `testSquareArea` (4×4 square → 16), `testDegeneratePolygonAreaIsZero` (2 points → 0), `testFormatLength` (3.417 → "3.42 m"), `testFormatArea` (18.64 → "18.6 m²"), `testBoundsEmptyIsNil`.
- [ ] Implement with the shoelace formula, abs value. Format uses `String(format:)` so the decimal separator stays "." in every locale.
- [ ] CI: install xcodegen with brew, `xcodegen generate`, `xcodebuild test` on an iPhone simulator, then `xcodebuild build -sdk iphoneos CODE_SIGNING_ALLOWED=NO`, package the .ipa, upload the artifact.
- [ ] Commit.

### Task 2: ScanStore
**Files:** `RoomScanner/Model/ScanStore.swift`, `RoomScannerTests/ScanStoreTests.swift`
**Interfaces → Produces:** `struct ScanMeta: Codable, Identifiable { id: UUID; name: String; created: Date; area: Float; isMerged: Bool }`; `@MainActor final class ScanStore: ObservableObject { init(root: URL); @Published var scans: [ScanMeta]; func folder(for id: UUID) -> URL; func save(name: String, roomJSON: Data, usdzURL: URL?, area: Float, isMerged: Bool) throws -> ScanMeta; func rename(_ id: UUID, to: String) throws; func delete(_ id: UUID) throws; func reload() }`
- [ ] Tests (temp dir): `testSaveAndReload`, `testEmptyNameDefaults` (→ "Room 1"), `testRenameTrimsWhitespace`, `testDelete`, `testCorruptFolderSkipped` (folder with bad meta.json is ignored).
- [ ] Implement. Newest scans first. Commit.

### Task 3: Scan list (home screen)
**Files:** `RoomScanner/UI/ScanListView.swift`. It consumes ScanStore and shows name, date and area, swipe to delete, rename through context menu, a "New scan" button, and a "Merge" button with multi-select (≥2).
- [ ] Build passes in CI. Commit.

### Task 4: Capture
**Files:** `RoomScanner/Scan/CaptureView.swift` (UIViewRepresentable around `RoomCaptureView`, delegate gets `CapturedRoom` from `captureView(didPresent:error:)`), `RoomScanner/Scan/CaptureScreen.swift` (Done/Cancel, name prompt, then `ScanStore.save`). Area is the sum of `floors` polygon areas (`polygonCorners` x/z) via RoomMath. Export USDZ with `room.export(to:exportOptions: .parametric)`.
- [ ] Unsupported device shows "This iPhone has no LiDAR". Cancel saves nothing. Commit.

### Task 5: Review screens
**Files:** `RoomScanner/Review/ModelView.swift` (SCNView loads model.usdz, allowsCameraControl), `RoomScanner/Review/FloorPlanView.swift` (SwiftUI Canvas, walls projected to x/z using `transform` + `dimensions.x`, labeled with formatLength, area in header), `RoomScanner/Review/ScanDetailView.swift` (segmented 3D | Plan, Share button).
- [ ] Commit.

### Task 6: Merge
**Files:** `RoomScanner/Merge/MergeService.swift`: `func merge(_ rooms: [CapturedRoom]) async throws -> CapturedStructure` using `StructureBuilder(options: [.beautifyObjects])`. The result is saved via ScanStore with `isMerged: true`. A failure shows an alert and the originals are untouched.
- [ ] Commit.

### Task 7: Export
**Files:** `RoomScanner/Export/Exporter.swift`: `static func objURL(fromUSDZ: URL) throws -> URL` (MDLAsset → export .obj into temp), `static func pdf(meta: ScanMeta, room: CapturedRoom) -> URL` (A4, title, date, area, floor plan drawing with lengths, via UIGraphicsPDFRenderer). The share sheet offers USDZ, OBJ and PDF.
- [ ] Commit.

### Task 8: Install guide
**Files:** `README.md` with GitHub upload → Actions artifact → Sideloadly → Developer Mode → trust profile, in plain English.
- [ ] Commit.
