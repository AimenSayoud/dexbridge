<div align="center">

<img src="scripts/galaxdeck_cover.png" width="100%" alt="GalaxDeck — Samsung DeX and Android Continuity for macOS" />

<br />

<img src="scripts/galaxdeck_icon_master.png" width="84" height="84" alt="GalaxDeck App Icon" />

# GalaxDeck

**Native Samsung DeX for macOS and Wireless Continuity for Android**

Stream One UI 8+ Samsung DeX at 60 FPS on Mac, mount phone storage in Finder without cables, route system audio between macOS and Android over Wi-Fi, mirror notifications with 2FA OTP autofill, and control your Mac from a pocket trackpad.

<p>
  <a href="https://github.com/AimenSayoud/galaxdeck/releases/latest/download/GalaxDeck-macOS.zip">
    <img src="https://img.shields.io/badge/Download_for_macOS-15%2B_(ZIP)-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="Download GalaxDeck for macOS" />
  </a>
  <a href="https://github.com/AimenSayoud/galaxdeck/releases/latest/download/GalaxDeck-Android.apk">
    <img src="https://img.shields.io/badge/Download_for_Android-10%2B_(APK)-16a34a?style=for-the-badge&logo=android&logoColor=white" alt="Download GalaxDeck Android APK" />
  </a>
  <a href="https://galaxdeck.vercel.app">
    <img src="https://img.shields.io/badge/Website-galaxdeck.vercel.app-1e293b?style=for-the-badge" alt="GalaxDeck Website" />
  </a>
</p>

[All Releases & Checksums](https://github.com/AimenSayoud/galaxdeck/releases/latest) · [Quick Start](#quick-start) · [Architecture](#architecture-and-network-channels)

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-0f172a?style=flat-square)
![Android 10+](https://img.shields.io/badge/Android-10%2B-166534?style=flat-square)
![One UI 8 DeX](https://img.shields.io/badge/Samsung%20DeX-One%20UI%208%2B-1d4ed8?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6%20%2F%20SwiftUI-c2410c?style=flat-square)
![Kotlin Multiplatform](https://img.shields.io/badge/Kotlin%20Multiplatform-Compose-6d28d9?style=flat-square)

</div>

---

## Overview

Samsung discontinued *DeX for PC*, leaving macOS users without an official desktop experience for Samsung Galaxy devices or native continuity features such as wireless file drop, audio routing, and notification sync.

**GalaxDeck** solves this with a native **Swift 6 / SwiftUI** macOS menu bar application paired with a **Kotlin Multiplatform (Jetpack Compose)** Android companion app. It works over **USB**, **mobile hotspot**, **home or office Wi-Fi**, or **Tailscale** — with core continuity features operating even when USB and ADB are disconnected.

---

## Key Capabilities

| Capability | Description | Works Without USB / ADB |
|---|---|---|
| **Samsung DeX on macOS** | Streams One UI 8+ / Android DeX in a dynamically resizable `H.265` 60 FPS window (`scrcpy 5.1` `--flex-display`) with a floating control sidebar | Requires Wireless ADB (`5555`) or USB |
| **Two-Way File Sharing** | Drag and drop files or folders onto the Mac menu bar, or share directly from **Samsung My Files** and Gallery to `~/Downloads` | **Yes** (Companion Wi-Fi) |
| **Mac Audio to Phone** | Captures macOS system audio via `ScreenCaptureKit` and streams 48 kHz 16-bit PCM to Android `AudioTrack` with clock-drift compensation | **Yes** (Companion Wi-Fi) |
| **Phone Audio and Microphone** | Routes phone/DeX audio to Mac speakers, Phone, or Both, or uses your phone as a Mac microphone / voice memo recorder | Wireless ADB / USB (with Wi-Fi fallback) |
| **Notifications and 2FA Autofill** | Mirrors Android notifications to macOS banners, supports inline replies, and copies incoming 2FA verification codes to the Mac clipboard | **Yes** (Companion Wi-Fi) |
| **Remote Trackpad and Macros** | Multi-touch Mac trackpad control, keyboard shortcuts (`Cmd+C`, `Cmd+V`, Spotlight), and custom action macros from your phone | **Yes** (Companion Wi-Fi) |
| **Finder WebDAV and Local MCP** | One-click macOS **Finder** WebDAV mount scoped to `/sdcard`, plus a Bearer-authenticated local HTTP/MCP bridge for automation | Wireless ADB / USB (WebDAV) & Wi-Fi (MCP) |

---

## Samsung DeX Experience on macOS

GalaxDeck applies targeted optimizations for One UI 8+ virtual displays so wireless and wired DeX sessions remain crisp, responsive, and predictable:

- **Dynamic Flex Display (`--flex-display`)**: Resizing the macOS DeX window resizes the Android virtual display in real time without restarting `scrcpy`.
- **Tuned Encoding Presets**: Uses `1920x1080/160` with `H.265` at 60 FPS (`16 Mbps` over USB, `8 Mbps` over Wi-Fi) to avoid mobile encoder throttling.
- **Clean Pre-Launch Initialization**: Resets freeform desktop defaults cleanly before launch so phone and DeX window states do not conflict across sessions.
- **Persistent Workspace (`--no-vd-destroy-content`)**: Closing the DeX window preserves open Android apps instead of terminating your session.
- **Floating Sidebar, Pill, and Live App Switcher**:
  - **Floating Pill**: Draggable compact pill showing live battery percentage when working fullscreen.
  - **2-Column Control Rail**: Quick access to **Snap Left 1/2**, **Snap Right 1/2**, **Maximize**, **Zoom In / Zoom Out**, **Pull App**, **Privacy Shield (`Cmd+Shift+P`)**, and file/audio controls.
  - **Live Running DeX Apps**: Queries active DeX tasks via `dumpsys activity activities` so you can switch open apps directly from the macOS sidebar.
- **Guided USB Wireless ADB Recovery**: If your phone restarts and disables wireless debugging or changes its IP address, GalaxDeck detects the unreachable endpoint, notifies you to connect USB once, executes `adb tcpip 5555`, saves the refreshed address, and resumes DeX.

---

## Cable-Free Continuity (No ADB Required)

Even when no USB cable is attached and ADB is disabled:

- **Bonjour (`_galaxdeck._tcp`) and QR Pairing**: Scan the pairing QR code from the macOS Settings window once; subsequent connections discover your Mac automatically on the local network.
- **Two-Way File Drop (`:47893`)**: Send files or folders (zipped automatically) from macOS to `Download/GalaxDeck`, or share from **Samsung My Files** straight to `~/Downloads`.
- **Mac-to-Phone Audio (`:47896`)**: Stream macOS audio to your phone over raw TCP without virtual audio drivers like BlackHole, complete with jitter-buffer and drift telemetry.

---

## Requirements

- **Mac**: macOS 15+ (Apple Silicon or Intel), Homebrew packages `android-platform-tools` and `scrcpy` (`5.1+` recommended for `--flex-display`).
- **Android**: Android 10+ (API 29+). Samsung Galaxy with One UI / Samsung DeX is required for DeX desktop mode; all continuity features (file transfer, audio, notifications, trackpad) work on standard Android devices.

---

## Quick Start

### Option A: Install Prebuilt Releases (Recommended)

1. Download **`GalaxDeck-macOS.zip`** and **`GalaxDeck-Android.apk`** directly:
   - [Download GalaxDeck for macOS (.zip)](https://github.com/AimenSayoud/galaxdeck/releases/latest/download/GalaxDeck-macOS.zip)
   - [Download GalaxDeck for Android (.apk)](https://github.com/AimenSayoud/galaxdeck/releases/latest/download/GalaxDeck-Android.apk)
   - Or browse all assets on the [Releases page](https://github.com/AimenSayoud/galaxdeck/releases/latest).
2. Install required macOS CLI dependencies:
   ```bash
   brew install android-platform-tools scrcpy
   ```
3. Unzip `GalaxDeck-macOS.zip`, move **`GalaxDeck.app`** into `/Applications`, and launch it.
4. Install `GalaxDeck-Android.apk` on your phone (or via `adb install -r GalaxDeck-Android.apk`).
5. Open **Settings** in GalaxDeck on macOS and scan the QR code from the Android Companion app to pair.

### Option B: Build from Source

```bash
# 1. Install dependencies
brew install android-platform-tools scrcpy

# 2. Build and launch the macOS app
./scripts/build_app.sh
cp -R build/GalaxDeck.app /Applications/GalaxDeck.app
open -a /Applications/GalaxDeck.app

# 3. Build and install the Android Companion APK
cd companion-kmp
./gradlew :androidApp:assembleDebug
adb install -r androidApp/build/outputs/apk/debug/androidApp-debug.apk
```

---

## Architecture and Network Channels

```text
galaxdeck/
├── Sources/GalaxDeck/          # Native macOS app (Swift 6, SwiftUI, ScreenCaptureKit, Network.framework)
│   ├── Audio/                  # SystemAudioCapture + AudioBridgeServer (:47896)
│   ├── Services/               # ADB, scrcpy, Companion WS (:47892), BinaryDrop (:47893), MCP (:47894), WebDAV (:47895)
│   ├── ViewModels/             # BridgeViewModel (connection lifecycle, USB recovery, hybrid routing)
│   └── Views/                  # Menu bar cockpit, DeX floating sidebar & pill, Phone Files, Settings
├── companion-kmp/              # Kotlin Multiplatform + Jetpack Compose Android companion
│   ├── shared/                 # Shared protocol models and WebSocket client
│   └── androidApp/             # Foreground service, AudioTrack jitter sink, Trackpad, Samsung My Files integration
├── web/                        # Next.js product showcase website
├── docs/                       # Static GitHub Pages showcase
└── scripts/                    # App icons, cover banner, and macOS .app build script
```

| Channel / Service | Port / Protocol | Transport | Purpose |
|---|---|---|---|
| **Wireless ADB** | `5555` (TCP) | USB / Wi-Fi | `scrcpy` DeX streaming, window snapping, and live app inspection |
| **Companion Control** | `47892` (WebSocket) | Wi-Fi / LAN | QR-paired control channel, Bonjour `_galaxdeck._tcp`, clipboard, notifications |
| **Binary File Drop** | `47893` (TCP) | Wi-Fi / LAN | Token-authenticated bidirectional file and folder transfers |
| **Local Agent / MCP** | `47894` (HTTP) | `127.0.0.1` | Bearer-token protected JSON-RPC bridge for local automation |
| **Finder WebDAV** | `47895` (HTTP/WebDAV) | `127.0.0.1` | Auto-authenticated macOS Finder mount scoped to `/sdcard` |
| **AudioBridge** | `47896` (TCP PCM) | Wi-Fi / LAN | Low-latency 48 kHz 16-bit Mac-to-Phone system audio stream |

---

## Security and Permissions

- **Scoped Storage & Path Safety**: WebDAV (`:47895`) is bound strictly to `127.0.0.1`, uses per-session Basic credentials, and prevents path traversal outside `/sdcard`.
- **Authenticated Local APIs**: The Companion WebSocket (`:47892`), Binary Drop (`:47893`), AudioBridge (`:47896`), and local MCP endpoint (`:47894`) enforce per-session pairing/Bearer tokens, origin checks, and sanitized URL handoffs.
- **macOS Permissions**: Accessibility (remote input & DeX sidebar positioning), Screen & System Audio Recording (Mac-to-Phone audio & snapshots), Local Network, and Notifications.
- **Android Permissions**: Notification Listener access (optional, for mirroring & quick replies) and Foreground Service (`connectedDevice | mediaPlayback`).
- **Release Signing**: Configure `DEXBRIDGE_STORE_PASSWORD`, `DEXBRIDGE_KEY_PASSWORD`, `DEXBRIDGE_STORE_FILE`, and `DEXBRIDGE_KEY_ALIAS` via environment variables or `~/.gradle/gradle.properties`.

---

## Keywords

Samsung DeX macOS, Samsung DeX for Mac, One UI 8 DeX Mac, scrcpy flex-display macOS, Android Continuity macOS, wireless file transfer Mac to Android without ADB, Finder WebDAV Android, Mac audio to Android Wi-Fi, SwiftUI Kotlin Multiplatform.
