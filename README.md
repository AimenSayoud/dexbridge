<div align="center">

<img src="scripts/dexbridge_icon_master.png" width="112" height="112" alt="DexBridge Icon" />

# DexBridge

**Turn your Mac and Android phone into one seamless workspace — full Samsung DeX on macOS, wireless file drops, live Mac-to-Phone audio, mirrored notifications with 2FA autofill, and a pocket trackpad.**

*Built for Samsung Galaxy (One UI 8 / Android 16 DeX) & Android, crafted natively in SwiftUI + Kotlin Multiplatform.*

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black)
![Android 10+](https://img.shields.io/badge/Android-10%2B-3DDC84)
![One UI 8 DeX](https://img.shields.io/badge/Samsung%20DeX-One%20UI%208-1428A0)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138)
![Kotlin Multiplatform](https://img.shields.io/badge/KMP-Compose-7F52FF)

</div>

---

Samsung discontinued *DeX for PC*, and macOS never got Continuity for Android. **DexBridge** brings them both together — and goes further. Plug in a cable or connect over your phone's hotspot/Wi-Fi, scan one QR code, and your phone and Mac work as a single machine.

## What You Can Do

### 🖥️ Full Samsung DeX in a Native Mac Window
- **One UI 8 & Android 16 Ready** — launches DeX inside a smooth `H.265` 60 FPS virtual display (`--flex-display`) that resizes live as you drag the Mac window, and keeps your apps alive when you close it.
- **Floating DeX Sidebar** — a frosted-glass control dock beside (or inside fullscreen) DeX that shrinks to a tiny unobtrusive pill with live battery %. Snap Android windows left/right/full, pull the app on your phone screen straight into DeX, or hide everything instantly with **Privacy Shield (`⌘⇧P`)**.
- **Smart USB Recovery** — if your phone restarted overnight and wireless ADB turned off, DexBridge notices, asks you to plug in USB once, runs `adb tcpip 5555`, saves the new IP, and launches DeX automatically.

### 📁 Two-Way File Sharing — Even Without ADB or a Cable
- **Mac → Phone**: Click **Send / APK** or drop any file or folder onto DexBridge. If ADB is connected it pushes directly (or installs APKs); if you're **away from your cable with no DeX running**, it streams over Wi-Fi straight into `Download/DexBridge` via the companion app.
- **Phone → Mac**: Share from **Samsung My Files**, Gallery, or any Android app's Share sheet straight into `~/Downloads` on your Mac.
- **Finder Mount**: One click mounts your phone's storage right inside **macOS Finder**.

### 🔊 Hybrid Audio & Mic
- **Mac Audio → Phone (No USB / No ADB)** — stream everything your Mac plays to your phone's speakers or headphones over Wi-Fi (`ScreenCaptureKit` → Android `AudioTrack` with continuous clock-drift correction so latency stays flat for hours).
- **Phone Audio & Mic → Mac** — route phone audio to your Mac speakers, both devices, or use your phone as a live Mac microphone / voice memo recorder during DeX sessions.

### 🔔 Notifications, 2FA Codes & Universal Clipboard
- **Reply from macOS** — phone notifications appear as native macOS banners with inline reply and dismiss.
- **Instant 2FA OTP** — verification codes are detected automatically and copied to your Mac clipboard ready to paste.
- **Two-Way Clipboard** — copy on your phone, paste on your Mac (and vice versa).

### 🖱️ Your Phone as a Mac Trackpad, Keyboard & Macro Deck
- **Multi-Touch Trackpad & Keyboard** — control your Mac from the couch, send `⌘C` / `⌘V` / `⌘Z` / Spotlight, or trigger custom Mac app/URL/script macros (protected by **Fingerprint / Biometric** lock if you want).
- **Live Telemetry** — see Mac CPU, RAM, and battery on your phone, and phone battery, temperature, and Wi-Fi latency on your Mac.

### 🤖 AI-Ready (Local MCP Server)
- Expose your phone safely to local AI assistants on `127.0.0.1:47894` (Bearer-token authenticated) to check phone status, capture DeX screenshots, send files, open URLs, or toggle Privacy Shield.

---

## Quick Start

1. **Install prerequisites on Mac**:
   ```bash
   brew install android-platform-tools scrcpy
   ```
2. **Build & launch DexBridge on Mac**:
   ```bash
   ./scripts/build_app.sh
   cp -R build/DexBridge.app /Applications/DexBridge.app
   open -a /Applications/DexBridge.app
   ```
3. **Install the Android Companion** (`companion-kmp`):
   ```bash
   cd companion-kmp
   ./gradlew :androidApp:assembleDebug
   adb install -r androidApp/build/outputs/apk/debug/androidApp-debug.apk
   ```
4. **Pair in 2 seconds**: Open **Settings** in DexBridge on Mac → scan the QR code with the Android app. Bonjour auto-connect handles everything after that.

---

## Project Structure

- `Sources/DexBridge/` — Native macOS menu bar app (Swift 6, SwiftUI, `ScreenCaptureKit`, `Network.framework`, `CoreGraphics`).
- `companion-kmp/` — Kotlin Multiplatform + Jetpack Compose Android companion app (shared protocol + foreground service, `AudioTrack` jitter-buffered sink, `NsdManager` Bonjour discovery, Samsung My Files & Share sheet integration).
- `scripts/build_app.sh` — Packages `build/DexBridge.app` with `DexBridge.icns` and ad-hoc signing.

<details>
<summary>Ports, Permissions & Security Details</summary>

| Service | Port | Notes |
|---|---|---|
| ADB Wireless | `5555` | Used for `scrcpy` DeX display, window snapping, and Finder WebDAV |
| Companion WebSocket | `47892` | Paired via 24-byte QR token; Bonjour `_dexbridge._tcp` |
| Binary File Drop | `47893` | Token-authenticated raw TCP file transfers both ways |
| MCP JSON-RPC | `47894` | Bound to `127.0.0.1`, requires `Authorization: Bearer <token>` (copyable in Settings) & blocks browser `Origin` |
| Finder WebDAV | `47895` | Bound to `127.0.0.1`, per-session Basic auth, traversal-protected under `/sdcard` |
| Mac → Phone Audio | `47896` | Token-authenticated raw TCP 48 kHz 16-bit PCM stream |

- **macOS Permissions**: Accessibility (trackpad/keyboard & DeX sidebar), Screen & System Audio Recording (Mac → Phone audio & screenshots), Local Network, Notifications.
- **Android Permissions**: Notification Access (for mirroring/replies), Foreground Service (`connectedDevice | mediaPlayback`).
- **Release Signing**: Configure `DEXBRIDGE_STORE_PASSWORD`, `DEXBRIDGE_KEY_PASSWORD`, `DEXBRIDGE_STORE_FILE`, and `DEXBRIDGE_KEY_ALIAS` via env vars or `~/.gradle/gradle.properties`.

</details>
