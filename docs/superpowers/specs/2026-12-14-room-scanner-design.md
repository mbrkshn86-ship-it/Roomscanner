# Room Scanner app — design (approved 2026-12-14)

## Intent
Mehmet Burak wants his own free iPhone app to scan rooms with the LiDAR on his iPhone 18 Pro Max. He has no Mac, only Windows PCs.

## Goals
- Scan: tap "New scan", walk around, see the live outline as Apple RoomPlan finds walls, doors, windows and furniture.
- Review: rotate and zoom the 3D model, view a 2D floor plan with wall lengths and the room area in m².
- Save: each scan gets a name and is stored on the phone. Rooms can be scanned one after another and merged into one floor (RoomPlan StructureBuilder).
- Export: a USDZ 3D model (opens in Blender), an OBJ model, and a PDF floor plan with measurements, sent out through the iOS share sheet.

## Non-goals
No accounts, no server, no App Store release for now, no Android.

## Constraints
- Needs a LiDAR iPhone running iOS 17 or later. RoomPlan only.
- No Mac. The app is built on GitHub Actions macOS runners as an unsigned .ipa, then signed and installed from Windows with Sideloadly using a free Apple ID (7-day expiry).
- Claude can't compile iOS code in its workspace, so the code is kept simple and leans on Apple's documented APIs.

## Approaches
1. **Native Swift + RoomPlan, built in the cloud (picked).** It gives the best scans, is free, and is what Apple supports.
2. React Native / Expo with a RoomPlan module. It adds layers for no gain and RoomPlan still needs native code.
3. Unity with ARKit meshing. It's heavier, and you'd have to write the room detection (walls, doors) yourself.

## Decided how
SwiftUI, iOS 17 minimum. XcodeGen project.yml so no .xcodeproj has to be made by hand. The GitHub Actions workflow builds with code signing off and uploads Payload.ipa as an artifact.

## Left to the builder
File layout, PDF styling, icon (plain placeholder).
