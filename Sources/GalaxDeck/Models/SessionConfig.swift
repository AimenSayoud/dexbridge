import Foundation

enum DisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case virtualDesktop = "Virtual Desktop"
    case mirrorPhone = "Mirror Phone"
    case dexDisplayID = "DeX Display ID"
    case camera = "Phone Camera"

    var id: String { rawValue }
}

enum CameraFacing: String, Codable, CaseIterable, Identifiable, Sendable {
    case back = "back"
    case front = "front"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .back: return "Rear Camera"
        case .front: return "Front Camera"
        }
    }
}

enum AudioRoute: String, Codable, CaseIterable, Identifiable, Sendable {
    case mac = "Mac"
    case phone = "Phone"
    case both = "Both"

    var id: String { rawValue }
}

enum VideoCodec: String, Codable, CaseIterable, Identifiable, Sendable {
    case h264 = "h264"
    case h265 = "h265"
    case av1 = "av1"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .h264: return "H.264 (Best for Intel)"
        case .h265: return "H.265 (HEVC)"
        case .av1: return "AV1 (Sharpest / Newest)"
        }
    }
}

enum ResolutionPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case smooth1080p = "1080p Smooth"
    case retinaCrisp = "Retina Crisp"
    case lowBandwidth = "Hotspot Saver"
    case custom = "Custom"

    var id: String { rawValue }

    var dimensions: (width: Int, height: Int, dpi: Int, bitrateMbps: Int, fps: Int)? {
        switch self {
        case .smooth1080p: return (1920, 1080, 160, 16, 60)
        case .retinaCrisp: return (2560, 1600, 200, 18, 60)
        case .lowBandwidth: return (1600, 900, 140, 6, 60)
        case .custom: return nil
        }
    }
}

struct PinnedApp: Codable, Identifiable, Equatable, Sendable {
    var id: String { packageName }
    let name: String
    let packageName: String

    static let defaults: [PinnedApp] = [
        PinnedApp(name: "Gallery", packageName: "com.sec.android.gallery3d"),
        PinnedApp(name: "My Files", packageName: "com.sec.android.app.myfiles"),
        PinnedApp(name: "Calendar", packageName: "com.samsung.android.calendar"),
        PinnedApp(name: "Settings", packageName: "com.android.settings")
    ]
}

struct PhoneTelemetry: Equatable, Sendable {
    let batteryLevel: Int
    let isCharging: Bool
    let temperatureC: Double?
}

struct SessionConfig: Codable, Equatable, Sendable {
    var preset: ResolutionPreset = .smooth1080p
    var displayMode: DisplayMode = .virtualDesktop
    var width: Int = 1920
    var height: Int = 1080
    var dpi: Int = 160
    var dexDisplayID: Int = 2
    var cameraFacing: CameraFacing = .back
    var bitrateMbps: Int = 16
    var maxFPS: Int = 60
    var codec: VideoCodec = .h265
    var hidKeyboard: Bool = true
    var stayAwake: Bool = true
    var turnScreenOff: Bool = false
    var audioRoute: AudioRoute = .mac
    var recordSession: Bool = false
    var hideOnScreenKeyboard: Bool = true
    /// `Optional` keeps Codable backwards-compatible with saved UserDefaults configs.
    var flexDisplayEnabled: Bool? = true
    var keepVDAppsOnCloseEnabled: Bool? = false
    var desktopMouseBindingsEnabled: Bool? = true
    var borderlessWindowEnabled: Bool? = false
    var autoTransportProfileEnabled: Bool? = true
    var autoFitDexWindowsEnabled: Bool? = true
    var imageClipboardSyncEnabled: Bool? = false
    var autoClipboardSyncEnabled: Bool? = true
    var autoStartRemoteTunnelEnabled: Bool? = false
    var dropFolderEnabled: Bool? = false
    var audioSourceKindRaw: String? = AudioCaptureSourceKind.blackhole.rawValue
    var audioMonitorEnabled: Bool? = true
    var audioMonitorVolumeValue: Double? = 1.0
    var audioUpstreamVolumeValue: Double? = 1.0
    var audioPreferUSBEnabled: Bool? = true
    var androidPointerSpeedValue: Int? = 0
    var androidScrollSpeedValue: Int? = 3
    var targetDisplayName: String = "Auto"

    var flexDisplay: Bool {
        get { flexDisplayEnabled ?? true }
        set { flexDisplayEnabled = newValue }
    }

    var keepVirtualDisplayAppsOnClose: Bool {
        get { keepVDAppsOnCloseEnabled ?? false }
        set { keepVDAppsOnCloseEnabled = newValue }
    }

    var borderlessWindow: Bool {
        get { borderlessWindowEnabled ?? false }
        set { borderlessWindowEnabled = newValue }
    }

    var autoTransportProfile: Bool {
        get { autoTransportProfileEnabled ?? true }
        set { autoTransportProfileEnabled = newValue }
    }

    var autoFitDexWindows: Bool {
        get { autoFitDexWindowsEnabled ?? true }
        set { autoFitDexWindowsEnabled = newValue }
    }

    var imageClipboardSync: Bool {
        get { imageClipboardSyncEnabled ?? false }
        set { imageClipboardSyncEnabled = newValue }
    }

    var autoClipboardSync: Bool {
        get { autoClipboardSyncEnabled ?? true }
        set { autoClipboardSyncEnabled = newValue }
    }

    var autoStartRemoteTunnel: Bool {
        get { autoStartRemoteTunnelEnabled ?? false }
        set { autoStartRemoteTunnelEnabled = newValue }
    }

    var dropFolderSync: Bool {
        get { dropFolderEnabled ?? false }
        set { dropFolderEnabled = newValue }
    }

    var audioSourceKind: AudioCaptureSourceKind {
        get { audioSourceKindRaw.flatMap(AudioCaptureSourceKind.init(rawValue:)) ?? .blackhole }
        set { audioSourceKindRaw = newValue.rawValue }
    }

    var audioMonitor: Bool {
        get { audioMonitorEnabled ?? true }
        set { audioMonitorEnabled = newValue }
    }

    var audioMonitorVolume: Double {
        get { audioMonitorVolumeValue ?? 1.0 }
        set { audioMonitorVolumeValue = min(max(newValue, 0.0), 1.0) }
    }

    var audioUpstreamVolume: Double {
        get { audioUpstreamVolumeValue ?? 1.0 }
        set { audioUpstreamVolumeValue = min(max(newValue, 0.0), 1.0) }
    }

    var audioPreferUSB: Bool {
        get { audioPreferUSBEnabled ?? true }
        set { audioPreferUSBEnabled = newValue }
    }

    var desktopMouseBindings: Bool {
        get { desktopMouseBindingsEnabled ?? true }
        set { desktopMouseBindingsEnabled = newValue }
    }

    var androidPointerSpeed: Int {
        get { androidPointerSpeedValue ?? 0 }
        set { androidPointerSpeedValue = min(max(newValue, -7), 7) }
    }

    var androidScrollSpeed: Int {
        get { androidScrollSpeedValue ?? 3 }
        set { androidScrollSpeedValue = min(max(newValue, 1), 5) }
    }
    var fullscreenOnExternalDisplay: Bool = true

    var autoReconnect: Bool = true
    var autoConnectOnHotspot: Bool = false
    var launchAtLogin: Bool = false
    var mirrorNotifications: Bool = true
    var autoCopyOTP: Bool = true
    var autoThermalGuard: Bool = true
    var autoBitrateGuard: Bool = false
    var autoPauseMacMedia: Bool = false
    var showDockedSidebar: Bool = true
    var enableMCPServer: Bool = true
    var enableWebDAVMount: Bool = true
    var lastConnectedHotspotIP: String = ""

    var manualIP: String = ""
    var tailscaleIP: String = ""
    var port: Int = 5555
    var retryIntervalSeconds: Double = 1.5
    var customScrcpyPath: String = ""
    var customAdbPath: String = ""
    var pinnedApps: [PinnedApp] = PinnedApp.defaults

    mutating func applyPreset(_ newPreset: ResolutionPreset) {
        preset = newPreset
        guard let dims = newPreset.dimensions else { return }
        width = dims.width
        height = dims.height
        dpi = dims.dpi
        bitrateMbps = dims.bitrateMbps
        maxFPS = dims.fps
    }

    mutating func applyOneUI8Optimal() {
        applyPreset(.smooth1080p)
        displayMode = .virtualDesktop
        codec = .h265
        flexDisplay = true
        keepVirtualDisplayAppsOnClose = false
        desktopMouseBindings = true
        hideOnScreenKeyboard = true
        hidKeyboard = true
        stayAwake = true
    }

    func buildScrcpyArguments(
        serial: String?,
        startAppPackage: String? = nil,
        windowTitleOverride: String? = nil,
        recordFileURL: URL? = nil,
        miniSidecar: Bool = false,
        windowOrigin: (x: Int, y: Int)? = nil,
        fullscreen: Bool = false,
        effectiveBitrateMbps: Int? = nil
    ) -> [String] {
        var args: [String] = []
        if let serial, !serial.isEmpty {
            args.append(contentsOf: ["-s", serial])
        }

        if miniSidecar {
            // Compact portrait floating sidecar for 13" MacBook corner
            args.append("--new-display=720x1280/240")
            args.append("--window-title=\(windowTitleOverride ?? "Mini Sidecar")")
            args.append("--always-on-top")
            args.append("--window-width=340")
            args.append("--window-height=600")
            if let windowOrigin {
                args.append("--window-x=\(windowOrigin.x)")
                args.append("--window-y=\(windowOrigin.y)")
            }
            if let startAppPackage, !startAppPackage.isEmpty {
                args.append("--start-app=\(startAppPackage)")
            }
        } else if let startAppPackage, !startAppPackage.isEmpty, displayMode != .camera {
            // Standalone app window sized cleanly for macOS tiling
            args.append("--new-display=1280x820/160")
            args.append("--window-title=\(windowTitleOverride ?? startAppPackage)")
            args.append("--start-app=\(startAppPackage)")
        } else {
            switch displayMode {
            case .virtualDesktop:
                if dpi > 0 {
                    args.append("--new-display=\(width)x\(height)/\(dpi)")
                } else {
                    args.append("--new-display=\(width)x\(height)")
                }
                args.append("--window-title=\(windowTitleOverride ?? "Samsung DeX (Samsung Galaxy)")")
                if flexDisplay {
                    args.append("--flex-display")
                }
                if keepVirtualDisplayAppsOnClose {
                    args.append("--no-vd-destroy-content")
                }
            case .mirrorPhone:
                args.append("--window-title=\(windowTitleOverride ?? "Samsung Galaxy Mirror")")
            case .dexDisplayID:
                args.append("--display-id=\(dexDisplayID)")
                args.append("--window-title=\(windowTitleOverride ?? "Samsung DeX")")
            case .camera:
                args.append(contentsOf: [
                    "--video-source=camera",
                    "--camera-facing=\(cameraFacing.rawValue)",
                    "--camera-size=1920x1080",
                    "--window-title=\(windowTitleOverride ?? "Samsung Galaxy Camera")"
                ])
            }
            if let windowOrigin {
                args.append("--window-x=\(windowOrigin.x)")
                args.append("--window-y=\(windowOrigin.y)")
            }
            if fullscreen {
                args.append("--fullscreen")
            } else if borderlessWindow {
                args.append("--window-borderless")
            }
        }

        if displayMode != .camera {
            if hideOnScreenKeyboard {
                args.append("--display-ime-policy=hide")
            }
            if hidKeyboard {
                args.append("-K")
            } else {
                args.append(contentsOf: ["--keyboard=sdk", "--prefer-text"])
            }
            if desktopMouseBindings {
                // Forward Right/Middle/Side clicks to DeX (context menus, new tabs);
                // hold Shift + Click for Back / Home / Recents / Notifications.
                args.append("--mouse-bind=++++:bhsn")
            }
            if stayAwake {
                args.append("--stay-awake")
            }
            if turnScreenOff {
                args.append("--turn-screen-off")
            }
        }

        let isWireless = serial?.contains(":") == true
        let audioBufferMs = (autoTransportProfile && isWireless) ? 40 : 20
        switch audioRoute {
        case .mac:
            args.append("--audio-buffer=\(audioBufferMs)")
        case .phone:
            args.append("--no-audio")
        case .both:
            args.append(contentsOf: ["--audio-source=playback", "--audio-dup", "--audio-buffer=\(audioBufferMs)"])
        }

        if let recordFileURL {
            args.append("--record=\(recordFileURL.path)")
        }

        let chosenBitrate = effectiveBitrateMbps ?? bitrateMbps
        args.append(contentsOf: [
            "--render-driver=metal",
            "--video-codec=\(codec.rawValue)",
            "-b\(chosenBitrate)M",
            "--max-fps=\(maxFPS)"
        ])
        if autoTransportProfile && isWireless && displayMode != .camera {
            args.append("--video-buffer=0")
            args.append("--video-codec-options=i-frame-interval=1")
        }
        return args
    }

    func buildStudioWebcamArguments(serial: String?) -> [String] {
        var args: [String] = []
        if let serial, !serial.isEmpty {
            args.append(contentsOf: ["-s", serial])
        }
        args.append(contentsOf: [
            "--video-source=camera",
            "--camera-facing=\(cameraFacing.rawValue)",
            "--camera-size=1920x1080",
            "--camera-fps=60",
            "--no-audio",
            "--window-borderless",
            "--render-driver=metal",
            "--window-title=GalaxDeck Studio Webcam"
        ])
        return args
    }

    func buildMicStreamArguments(serial: String?) -> [String] {
        var args: [String] = []
        if let serial, !serial.isEmpty {
            args.append(contentsOf: ["-s", serial])
        }
        args.append(contentsOf: [
            "--audio-source=mic",
            "--no-video",
            "--no-window"
        ])
        return args
    }

    func buildVoiceMemoArguments(serial: String?, outputURL: URL) -> [String] {
        var args: [String] = []
        if let serial, !serial.isEmpty {
            args.append(contentsOf: ["-s", serial])
        }
        args.append(contentsOf: [
            "--audio-source=mic",
            "--no-video",
            "--no-window",
            "--no-audio-playback",
            "--record=\(outputURL.path)"
        ])
        return args
    }

    func previewCommand(scrcpyBinary: String, serial: String?) -> String {
        let parts = [scrcpyBinary] + buildScrcpyArguments(serial: serial)
        return parts.joined(separator: " ")
    }
}

struct ADBDevice: Identifiable, Equatable, Sendable {
    let serial: String
    let state: String
    let model: String?

    var id: String { serial }
    var isReady: Bool { state == "device" }
    var isWireless: Bool { serial.contains(":") }
}

struct LogEntry: Identifiable, Equatable, Sendable {
    enum Level: String, Sendable {
        case info = "INFO"
        case success = "OK"
        case warning = "WARN"
        case error = "ERR"
    }

    let id = UUID()
    let timestamp: Date
    let level: Level
    let message: String
}

enum BridgeStatus: Equatable, Sendable {
    case idle
    case waitingForPhone(attempt: Int, targetIP: String)
    case launchingScrcpy(serial: String)
    case running(serial: String)
    case error(String)

    var isBusy: Bool {
        switch self {
        case .waitingForPhone, .launchingScrcpy, .running:
            return true
        case .idle, .error:
            return false
        }
    }
}
