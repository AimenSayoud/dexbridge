<div align="center">

<img src="scripts/dexbridge_cover.png" width="100%" alt="DexBridge Hero Banner" />

<br />

<img src="scripts/dexbridge_icon_master.png" width="84" height="84" alt="DexBridge Icon" />

# DexBridge

**Samsung DeX on macOS — plus Continuity for Android.**  
*Wireless DeX, cable-free file sharing, live Mac → Phone audio, mirrored notifications with 2FA autofill, and a pocket trackpad.*

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?style=flat-square)
![Android 10+](https://img.shields.io/badge/Android-10%2B-3DDC84?style=flat-square)
![One UI 8 DeX](https://img.shields.io/badge/Samsung%20DeX-One%20UI%208-1428A0?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square)
![Kotlin Multiplatform](https://img.shields.io/badge/KMP-Compose-7F52FF?style=flat-square)

</div>

---

Samsung discontinued *DeX for PC*, and macOS never got Continuity for Android. **DexBridge** bridges that gap natively in **SwiftUI** and **Kotlin Multiplatform** — connect over USB, your phone's hotspot, home Wi-Fi, or Tailscale, scan one QR code, and use both devices as one workspace.

## Highlights

| | What it does | Works without USB / ADB? |
|---|---|---|
| 🖥️ **Samsung DeX on Mac** | Runs One UI 8 / Android 16 DeX in a resizable `H.265` 60 FPS window (`--flex-display`) with a frosted-glass **Floating Sidebar** & fullscreen pill | Wireless ADB (`5555`) or USB |
| 📁 **Two-Way File Drop** | Drop files/folders onto the Mac menu bar, or share from **Samsung My Files** & Gallery straight to `~/Downloads` | ✅ **Yes** (Companion Wi-Fi) |
| 🔊 **Mac Audio → Phone** | Stream everything your Mac plays to your phone's speakers/headphones with smooth clock-drift correction | ✅ **Yes** (Companion Wi-Fi) |
| 🎙️ **Phone Audio & Mic** | Route DeX audio to Mac speakers/both, or use your phone as a live Mac mic / voice memo recorder | Wireless ADB / USB |
| 🔔 **Notifications & 2FA** | Reply to phone messages from macOS banners and auto-copy 2FA OTP codes to your Mac clipboard | ✅ **Yes** (Companion Wi-Fi) |
| 🖱️ **Trackpad & Macros** | Control your Mac with multi-touch gestures, keyboard shortcuts (`⌘C`/`⌘V`/`Spotlight`), and fingerprint-locked macros | ✅ **Yes** (Companion Wi-Fi) |
| 📂 **Finder Mount & AI** | One-click **Finder** WebDAV mount for phone storage, plus a local Bearer-authenticated **MCP server** for AI agents | Wireless ADB / USB |

---

## Designed for Real-World Workflows

### 🖥️ One UI 8 DeX That Feels Native on macOS
- **Live Window Resizing (`--flex-display`)**: Drag the DeX window to any size and Android adapts dynamically without restarting `scrcpy`.
- **Keep Apps Alive (`--no-vd-destroy-content`)**: Close the Mac DeX window without losing your open Android workspace.
- **Floating Pill & Control Dock**: Shrink the DeX sidebar into a subtle frosted-glass pill with live battery % when working fullscreen, or expand it to snap Android windows, pull phone apps into DeX, or trigger **Privacy Shield (`⌘⇧P`)**.
- **Smart Restart Recovery**: When your phone reboots and Android turns off wireless ADB, DexBridge detects it, prompts you to plug in USB once, runs `adb tcpip 5555`, saves the new IP, and launches DeX automatically.

### 📁 Cable-Free File Sharing & Samsung My Files
- **Send / APK** on Mac automatically switches to Wi-Fi Companion mode when no USB cable or DeX session is active — folders are zipped on the fly and saved to `Download/DexBridge` on your phone.
- **My Files** on Android opens **Samsung My Files** directly so you can send documents, APKs, or media straight to `~/Downloads` on your Mac.

### 🔊 Hybrid Audio Without Compromise
- **Mac → Phone** uses `ScreenCaptureKit` over raw TCP (`:47896`) into Android's `AudioTrack` with ±0.2% rate-trimmed drift correction — no BlackHole, no ADB, and no audio creep.
- **Phone → Mac** uses `scrcpy` when DeX/ADB is active so even protected/DRM apps play cleanly through your Mac speakers.

---

## Quick Start

1. **Install Mac dependencies**:
   ```bash
   brew install android-platform-tools scrcpy
   ```
2. **Build & launch DexBridge on Mac**:
   ```bash
   ./scripts/build_app.sh
   cp -R build/DexBridge.app /Applications/DexBridge.app
   open -a /Applications/DexBridge.app
   ```
3. **Install the Android Companion** (`companion-kmp/`):
   ```bash
   cd companion-kmp
   ./gradlew :androidApp:assembleDebug
   adb install -r androidApp/build/outputs/apk/debug/androidApp-debug.apk
   ```
4. **Pair once**: Open **Settings** in DexBridge on Mac and scan the QR code from the Android app. Bonjour (`_dexbridge._tcp`) handles reconnection automatically after that.

---

## Project Layout

```text
dex/
├── Sources/DexBridge/          # Native macOS app (Swift 6, SwiftUI, ScreenCaptureKit, Network.framework)
│   ├── Audio/                  # ScreenCaptureKit capture + TCP audio server (:47896)
│   ├── Services/               # ADB, scrcpy, Companion WS (:47892), BinaryDrop (:47893), MCP (:47894), WebDAV (:47895)
│   ├── ViewModels/             # BridgeViewModel (connection loop, USB recovery, hybrid routing)
│   └── Views/                  # Menu bar cockpit, DeX floating sidebar & pill, Phone Files, Settings
├── companion-kmp/              # Kotlin Multiplatform + Jetpack Compose Android companion
│   ├── shared/                 # Cross-platform protocol & WebSocket client
│   └── androidApp/             # Foreground service, AudioTrack jitter sink, Trackpad, Samsung My Files & Share
└── scripts/                    # App icon assets, cover banner, and macOS .app bundler
```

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
- **Release Signing**: Set `DEXBRIDGE_STORE_PASSWORD`, `DEXBRIDGE_KEY_PASSWORD`, `DEXBRIDGE_STORE_FILE`, and `DEXBRIDGE_KEY_ALIAS` via env vars or `~/.gradle/gradle.properties`.

</details>
