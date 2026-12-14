# Room Scanner

A free iPhone app that scans rooms with LiDAR (Apple RoomPlan). It shows a 3D model and a floor plan with wall lengths and m², merges rooms into one floor, and exports USDZ, OBJ (Blender) and PDF.

Needs an iPhone with LiDAR (12 Pro or newer Pro / Pro Max) on iOS 17 or later.

## 1. Put the code on GitHub (one time)
1. Make a free account at github.com.
2. Tap **+ → New repository**, name it `RoomScanner`, choose **Public** (Mac build minutes are free for public repos), and create it.
3. On the empty repo page, click **uploading an existing file**. Unzip `RoomScanner.zip` on your PC and drag **everything inside it** into the page, including the hidden `.github` folder. Click **Commit changes**.
   - If the `.github` folder doesn't upload: click **Add file → Create new file**, type `.github/workflows/build.yml` as the name, paste that file's contents, and commit.

## 2. Let GitHub build the app
1. Open the **Actions** tab. A "Build app" run starts by itself (about 5–10 minutes).
2. A green ✓ means it worked. Open the run and download **RoomScanner-ipa** at the bottom. Unzip it to get `RoomScanner.ipa`.
3. A red ✗ means something failed. Open the run, copy the red error lines, and send them to Claude.

## 3. Install it on your iPhone (Windows)
1. Install **iTunes from apple.com** (not the Microsoft Store version) and **Sideloadly** from sideloadly.io.
2. Plug in the iPhone with a cable and tap **Trust** on the phone.
3. Open Sideloadly, drag in `RoomScanner.ipa`, enter your Apple ID, and press **Start**.
4. On the iPhone: **Settings → Privacy & Security → Developer Mode → On** (it restarts).
5. **Settings → General → VPN & Device Management →** tap your Apple ID → **Trust**.

With a free Apple ID the app stops opening after 7 days. Repeat step 3 to reinstall **over the old app**. Don't delete the expired app first: deleting it also deletes your scans. To keep a backup, export your scans or copy them from the Files app (On My iPhone → Room Scanner).

## Tips for good scans
- Use good light and walk slowly along the walls, pointing at corners, doors and windows.
- To merge rooms into one floor, scan them **one after another without closing the app**, then tap **Select**, pick the rooms, and tap **Merge**.
