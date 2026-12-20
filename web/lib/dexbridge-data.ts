export type BridgeMode = "full" | "no-adb" | "dex";

export interface ModeOption {
  id: BridgeMode;
  label: string;
  tagline: string;
  badge: string;
}

export const MODE_OPTIONS: ModeOption[] = [
  {
    id: "full",
    label: "Full Suite",
    tagline: "All 6 channels active: DeX, Audio, Finder WebDAV, QR & AI Bridge",
    badge: "Complete Stack",
  },
  {
    id: "no-adb",
    label: "No USB / No ADB",
    tagline: "Pure Wi-Fi continuity: Files, AudioBridge :47896, Clips & QR",
    badge: "Zero Cable",
  },
  {
    id: "dex",
    label: "DeX / ADB Mode",
    tagline: "One UI 8 scrcpy 5.1 flex-display, 60 FPS H.265 & Floating Sidebar",
    badge: "60 FPS Desktop",
  },
];

export interface BentoFeature {
  id: string;
  title: string;
  subtitle: string;
  description: string;
  modes: BridgeMode[];
  tag: string;
  accent: "cyan" | "emerald" | "indigo" | "amber" | "violet";
  span?: "wide" | "normal";
  highlights: string[];
}

export const BENTO_FEATURES: BentoFeature[] = [
  {
    id: "dex-stream",
    title: "One UI 8 DeX Stream + Floating Sidebar",
    subtitle: "scrcpy 5.1 · --flex-display · H.265 60 FPS",
    description:
      "Dynamic virtual display resizing without restarts, clean pre-launch freeform reset, draggable floating pill, compact 2-column rail, live Running DeX Apps switcher, and one-click Zoom (+/-).",
    modes: ["full", "dex"],
    tag: "Desktop Mode",
    accent: "cyan",
    span: "wide",
    highlights: [
      "1920x1080/160 + H.265 16M (USB) / 8M (Wi-Fi)",
      "Live Running Apps switcher via dumpsys",
      "Snap Left ½, Right ½, Maximize & Pull App",
    ],
  },
  {
    id: "file-sharing",
    title: "Two-Way No-ADB File Sharing",
    subtitle: "WebDAV Auto-Auth :47895 · Samsung My Files",
    description:
      "Mount your phone directly in macOS Finder without typing credentials, push Mac files straight to Android, or pick files from Samsung My Files — even with USB and ADB disconnected.",
    modes: ["full", "no-adb"],
    tag: "No ADB Needed",
    accent: "emerald",
    highlights: [
      "Auto-authenticated Finder WebDAV mount",
      "Direct Samsung My Files picker integration",
      "Scoped safely to /sdcard with bearer token",
    ],
  },
  {
    id: "audio-routing",
    title: "Hybrid Wi-Fi Audio & Phone Mic",
    subtitle: "AudioBridge :47896 · Live RTT & Drift Telemetry",
    description:
      "Route audio to Mac, Phone, or Both seamlessly. Automatically falls back from scrcpy audio to AudioBridgeServer over Wi-Fi when ADB is absent.",
    modes: ["full", "no-adb", "dex"],
    tag: "Hybrid Audio",
    accent: "indigo",
    highlights: [
      "Mac / Phone / Both + Phone Mic toggle",
      "Real-time RTT, buffer ms & drift ppm stats",
      "Zero-cable Wi-Fi audio streaming",
    ],
  },
  {
    id: "qr-recovery",
    title: "Bonjour, QR Pairing & USB Recovery",
    subtitle: "Zero-config LAN + One-Tap adb tcpip 5555",
    description:
      "Scan the Mac QR code or tap a Bonjour peer to link instantly. If your phone restarts and changes IP, DexBridge detects it and offers a one-tap USB tcpip recovery prompt.",
    modes: ["full", "no-adb", "dex"],
    tag: "Instant Pair",
    accent: "amber",
    highlights: [
      "Automatic _dexbridge._tcp Bonjour discovery",
      "QR handshake exchanges host IP & auth token",
      "Guided adb tcpip 5555 recovery on IP change",
    ],
  },
  {
    id: "agent-bridge",
    title: "Authenticated Local Agent Bridge",
    subtitle: "HTTP Control API :47894 · Bearer Protected",
    description:
      "Script or trigger phone actions safely from local tools and AI workflows with per-session bearer auth, URL sanitization, and clipboard sync.",
    modes: ["full", "no-adb"],
    tag: "Automation",
    accent: "violet",
    highlights: [
      "Token-guarded local HTTP endpoints",
      "Safe URL & intent handoff without shell injection",
      "Instant Mac ↔ Android clipboard push",
    ],
  },
];

export interface ChannelRow {
  port: string;
  name: string;
  protocol: string;
  purpose: string;
  noAdb: boolean;
  modes: BridgeMode[];
}

export const CHANNELS: ChannelRow[] = [
  {
    port: "47894",
    name: "Agent & Control Bridge",
    protocol: "HTTP + Bearer Auth",
    purpose: "Clipboard sync, URL open, device status & safe local automation",
    noAdb: true,
    modes: ["full", "no-adb"],
  },
  {
    port: "47895",
    name: "Finder WebDAV & Files",
    protocol: "WebDAV / HTTP",
    purpose: "Two-way file transfers & auto-authenticated macOS Finder mount",
    noAdb: true,
    modes: ["full", "no-adb"],
  },
  {
    port: "47896",
    name: "AudioBridge Server",
    protocol: "UDP / PCM Stream",
    purpose: "Low-latency Wi-Fi Mac ↔ Phone audio routing without ADB",
    noAdb: true,
    modes: ["full", "no-adb"],
  },
  {
    port: "mDNS",
    name: "Bonjour Discovery",
    protocol: "_dexbridge._tcp",
    purpose: "Zero-IP discovery & QR pairing between macOS and Android",
    noAdb: true,
    modes: ["full", "no-adb", "dex"],
  },
  {
    port: "5555",
    name: "Wireless ADB",
    protocol: "ADB TCP/IP",
    purpose: "Guided adb tcpip 5555 recovery, app inspection & DeX launch",
    noAdb: false,
    modes: ["full", "dex"],
  },
  {
    port: "scrcpy",
    name: "DeX Flex Display",
    protocol: "scrcpy 5.1 / H.265",
    purpose: "60 FPS resizable One UI 8 DeX stream + Floating Sidebar",
    noAdb: false,
    modes: ["full", "dex"],
  },
];

export interface QuickStartTab {
  id: string;
  label: string;
  steps: { title: string; command: string; note: string }[];
}

export const QUICK_START_TABS: QuickStartTab[] = [
  {
    id: "macos",
    label: "macOS Cockpit",
    steps: [
      {
        title: "Build & launch DexBridge.app",
        command: "./scripts/build_app.sh && open build/DexBridge.app",
        note: "Compiles Swift release binary and bundles scrcpy & adb.",
      },
      {
        title: "Pair over Wi-Fi or QR",
        command: "# Click 'Show QR' in DexBridge menubar cockpit",
        note: "Links Android Companion without typing IP addresses.",
      },
      {
        title: "Launch One UI 8 DeX",
        command: "# Click 'Launch DeX' (resets freeform defaults cleanly)",
        note: "Starts scrcpy 5.1 H.265 60 FPS with Floating Sidebar.",
      },
    ],
  },
  {
    id: "android",
    label: "Android Companion",
    steps: [
      {
        title: "Build & install Companion APK",
        command: "./gradlew :androidApp:assembleDebug && adb install -r androidApp/build/outputs/apk/debug/androidApp-debug.apk",
        note: "KMP Android app with Samsung My Files & AudioBridge.",
      },
      {
        title: "Scan Mac QR or tap Bonjour peer",
        command: "# Open DexBridge on Galaxy -> Scan Mac QR Code",
        note: "Enables instant Files, Clips, Audio & Lock Mac actions.",
      },
      {
        title: "Optional: Enable Wireless ADB",
        command: "adb tcpip 5555",
        note: "Or let macOS DexBridge prompt you automatically on IP change.",
      },
    ],
  },
  {
    id: "web",
    label: "Next.js Showcase",
    steps: [
      {
        title: "Run local dev server",
        command: "cd web && npm install && npm run dev",
        note: "Starts Next.js 16 App Router with Turbopack.",
      },
      {
        title: "Export static production bundle",
        command: "cd web && npm run build",
        note: "Outputs static HTML/CSS/JS into web/out/ for any host.",
      },
    ],
  },
];
