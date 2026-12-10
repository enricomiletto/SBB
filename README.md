# BeaconCarriage — build on the cloud, install from Windows (no Mac)

This repo builds the iPhone carriage‑finder on a **free GitHub Actions macOS
runner** and gives you an **unsigned `.ipa`** you install on your iPhone from
**Windows** — no Mac anywhere in the loop.

The app scans the SBB on‑board Eddystone beacons, decodes the carriage EVN, and
matches it against a bundled database of 48 trains to show which carriage of
which train you're in.

---

## The flow in three steps

### 1. Put this on GitHub
Easiest without any git setup:
1. Create a new **public** repo on github.com (public = free macOS minutes).
2. On the repo page: **Add file → Upload files**, drag in everything from this
   folder (`project.yml`, `Sources/`, `.github/`, `README.md`), keeping the
   folder structure, and commit.

Or, if you have git locally:
```bash
git init && git add . && git commit -m "BeaconCarriage"
git branch -M main
git remote add origin https://github.com/<you>/BeaconCarriage.git
git push -u origin main
```

### 2. Let Actions build it
- Pushing triggers the **Build iOS (unsigned IPA)** workflow automatically
  (or run it from the **Actions** tab → *Run workflow*).
- When it finishes (~3–5 min), open the run and download the
  **`BeaconCarriage-ipa`** artifact. Unzip it to get `BeaconCarriage.ipa`.

The runner regenerates the Xcode project with XcodeGen and builds it unsigned —
you don't need signing on the build side, because you sign at install time.

### 3. Install on your iPhone from Windows
Using **Sideloadly** (simplest for a one‑off):
1. Install **iTunes** (Apple's, from apple.com — provides the USB drivers) and
   **Sideloadly** (sideloadly.io).
2. Plug in your iPhone over USB, tap **Trust**.
3. Open Sideloadly, drag in `BeaconCarriage.ipa`, enter your **Apple ID**,
   press **Start**. It signs the app with your Apple ID and installs it.
4. On the iPhone: **Settings → General → VPN & Device Management** → tap your
   Apple ID → **Trust**.
5. iOS 16+: **Settings → Privacy & Security → Developer Mode** → turn **on** →
   restart.
6. Launch **Which Carriage**, allow Bluetooth, and stand in a carriage.

Prefer **AltStore** instead? It does the same signing but **auto‑refreshes** the
app over Wi‑Fi so it doesn't expire — install AltServer on Windows, then add the
`.ipa` from the AltStore app on the phone.

---

## Important caveats (free Apple ID)

- A free Apple ID signature **expires after 7 days** — the app stops opening
  until you re‑sign (re‑run Sideloadly, or let AltStore auto‑refresh).
- Free accounts allow **3 sideloaded apps** at a time.
- **Developer Mode** (step 5) is required for any sideloaded app on iOS 16+.
- Bluetooth scanning needs a **real device** — none of this runs in a Simulator.

## How it works

- `Sources/BeaconCarriageApp.swift` — CoreBluetooth scanner, the Eddystone
  decoder (first 12 ASCII digits of the UID frame = carriage EVN), and
  `Database` (loads `trains.json`, indexes carriages by EVN).
- `Sources/ContentView.swift` — the SwiftUI UI.
- `Sources/trains.json` — 48 trains / 1160 carriages (EVN, position, type,
  line, destination).
- `project.yml` — XcodeGen spec; the CI turns it into an `.xcodeproj`.

## If the build fails

Open the failed Actions run and read the log. The two steps that matter are
**Generate Xcode project** (XcodeGen) and **Build (unsigned)** (xcodebuild) — a
Swift error would show there with a file + line, which you can paste back to me
to fix.

## Later, if you get a Mac

Just run `brew install xcodegen && xcodegen generate` in this folder and open the
generated `BeaconCarriage.xcodeproj` — same project, built locally.
