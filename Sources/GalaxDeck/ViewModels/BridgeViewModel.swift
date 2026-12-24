import AppKit
import CoreAudio
import Foundation
import Observation
@preconcurrency import UserNotifications
import UniformTypeIdentifiers

private final class UpstreamPlayerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _player: UpstreamPlayer?

    var player: UpstreamPlayer? {
        get { lock.lock(); defer { lock.unlock() }; return _player }
        set { lock.lock(); defer { lock.unlock() }; _player = newValue }
    }

    func push(_ pcm: Data) {
        lock.lock()
        let p = _player
        lock.unlock()
        p?.push(pcm)
    }
}

struct ReceivedPhoneFile: Identifiable, Equatable, Sendable {
    let id = UUID()
    let name: String
    let url: URL
    let isAPK: Bool
    let timestamp: Date
}

@Observable
@MainActor
final class BridgeViewModel {
    var config: SessionConfig {
        didSet { saveConfig() }
    }

    var status: BridgeStatus = .idle
    var detectedGatewayIP: String?
    var connectedDevices: [ADBDevice] = []
    var telemetry: PhoneTelemetry?
    var actionFeedback: String?
    var logs: [LogEntry] = []
    var showLogs: Bool = false
    var showSettings: Bool = false
    var showFiles: Bool = false
    var currentRemotePath: String = "/sdcard/Download"
    var remoteFiles: [RemoteFileItem] = []
    var isLoadingFiles: Bool = false
    var discoveredApps: [PinnedApp] = []
    var clipboardHistory: [String] = []
    var latencyMs: Int?
    var phoneDarkMode: Bool = false
    var phoneDND: Bool = false
    var isPhoneMicActive: Bool = false
    var isMacAudioToPhoneActive: Bool = false
    var macAudioClients: [AudioClientSnapshot] = []
    var audioMode: AudioStreamMode = AudioStreamMode()
    var audioInputDevices: [AudioDeviceInfo] = []
    var audioMonitorOutputDevices: [AudioDeviceInfo] = []
    var audioAllOutputDevices: [AudioDeviceInfo] = []
    var selectedAudioInputID: AudioDeviceID?
    var selectedMonitorOutputID: AudioDeviceID?
    var selectedUpstreamOutputID: AudioDeviceID?
    var audioDownLevel: Float = 0
    var audioUpLevel: Float = 0
    var audioProblem: String?
    var audioLoopWarning: String?
    var activeAudioUpStream: AudioUpStreamInfo?
    var isAudioTestToneActive: Bool = false
    var isRemoteTunnelActive: Bool = false
    var remoteTunnelURL: String?
    var isAccessibilityMissingForZoom: Bool = false
    var isRecordingVoiceMemo: Bool = false
    var nowPlaying: NowPlayingInfo?
    var isPrivacyShieldOn: Bool = false
    var isAndroidBlurDisabled: Bool = false
    var liveDexDPI: Int = 160
    var sessionDataText: String?
    var companionDeviceName: String?
    var companionTransport: CompanionTransport?
    var lastClipPreview: String?
    var lastClipDirection: String?
    var lastClipTime: Date?
    var pairingQRImage: NSImage?
    var pairingURI: String?
    var receivedFromPhone: [ReceivedPhoneFile] = []
    var finderQuickActionInstalled: Bool = FinderQuickActionService.isInstalled
    var openAppNames: [String: String] = [:]
    var activeAppWindowCount: Int { appProcesses.count }

    var availableDisplayNames: [String] {
        ["Auto"] + NSScreen.screens.map(\.localizedName)
    }

    private let adbService = ADBService()
    private let scrcpyService = ScrcpyService()
    private let notificationBridge = NotificationBridgeService()
    private let hotKeyService = HotKeyService()
    private let companionServer = CompanionServerService()
    private var binaryDropServer: BinaryDropServer?
    private var mcpServer: MCPServerService?
    private var webdavServer: WebDAVServerService?
    private let notificationDelegate = NotificationActionDelegate()
    private let screenshotOverlay = ScreenshotOverlayController()
    private let sidebarController = DeXSidebarController()
    private let scrollZoomService = DeXScrollZoomService()
    private var waitTask: Task<Void, Never>?
    private var telemetryTask: Task<Void, Never>?
    private var sidebarSyncTask: Task<Void, Never>?
    private var notificationTask: Task<Void, Never>?
    private var clipboardTask: Task<Void, Never>?
    private var hotspotMonitorTask: Task<Void, Never>?
    private var companionTelemetryTask: Task<Void, Never>?
    private var feedbackTask: Task<Void, Never>?
    private var scrcpyProcess: SupervisedProcess?
    private var mainSessionID: UUID?
    private var micProcess: SupervisedProcess?
    private var audioBridgeServer: AudioBridgeServer?
    private var audioSource: (any AudioSource)?
    private var monitorPlayback: MonitorPlayback?
    private let upstreamPlayerBox = UpstreamPlayerBox()
    private var systemAudioCapture: SystemAudioCapture?
    private var hadAudioClient = false
    private let dropFolderWatcher = DropFolderWatcher()
    private let remoteTunnelService = RemoteTunnelService()
    private let autoFitWatcher = DeXAutoFitWatcher()
    private var webcamProcess: SupervisedProcess?
    private var voiceMemoProcess: SupervisedProcess?
    private var voiceMemoURL: URL?
    private var appProcesses: [String: SupervisedProcess] = [:]
    private var userInitiatedStop = false
    private var useDeskModePlacement = false
    private var lastClipboardChangeCount = NSPasteboard.general.changeCount
    private var lastSyncedClipboardText: String?
    private var sessionStartBytes: InterfaceByteCounts?
    private var didTriggerThermalGuard = false
    private var highLatencyStreak = 0
    private var wasPhoneCallActive = false
    private var pendingCompanionOffers: [String: String] = [:]
    private var dismissedUSBPromptGateway: String?
    private var lastProbedGateway: String?
    private var cachedDexDisplayID: Int?
    private static let configDefaultsKey = "GalaxDeck.SessionConfig.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.configDefaultsKey),
           var decoded = try? JSONDecoder().decode(SessionConfig.self, from: data) {
            if decoded.dpi == 240 && decoded.width == 1920 {
                decoded.dpi = 160
            }
            if decoded.bitrateMbps < 14 {
                decoded.bitrateMbps = 16
            }
            self.config = decoded
        } else {
            self.config = SessionConfig()
        }
        self.config.launchAtLogin = LoginItemService.isEnabled
        if self.config.dropFolderSync {
            startDropFolderWatcher()
        }
        startHotspotMonitorIfNeeded()
        startClipboardMonitor()
        registerHotKeys()
        startCompanionServer()
        if self.config.autoStartRemoteTunnel {
            startRemoteTunnel()
        }
    }

    func shutdownForQuit() {
        stopSession()
        remoteTunnelService.stop()
        dropFolderWatcher.stop()
        companionServer.stop()
        binaryDropServer?.stop()
    }

    var resolvedAdbPath: String? {
        adbService.adbPath(customPath: config.customAdbPath)
    }

    var resolvedScrcpyPath: String? {
        scrcpyService.scrcpyPath(customPath: config.customScrcpyPath)
    }

    var effectiveTargetIP: String {
        let manual = config.manualIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if !manual.isEmpty { return manual }
        return detectedGatewayIP ?? "192.168.43.1"
    }

    var activeSerial: String? {
        connectedDevices.first(where: { $0.isReady && $0.isWireless })?.serial
            ?? connectedDevices.first(where: { $0.isReady })?.serial
    }

    var menuBarIconName: String {
        switch status {
        case .idle:
            if companionDeviceName != nil {
                return companionTransport == .tunnel ? "globe" : "iphone.radiowaves.left.and.right"
            }
            return "rectangle.connected.to.line.below"
        case .waitingForPhone:
            return "antenna.radiowaves.left.and.right"
        case .launchingScrcpy, .running:
            return "display.and.arrow.down"
        case .error:
            return "exclamationmark.triangle"
        }
    }

    var statusTitle: String {
        switch status {
        case .idle:
            if let name = companionDeviceName {
                let via = companionTransport == .tunnel ? "Online · Cloudflare" : "Connected · Wi-Fi"
                return "\(via) (\(name))"
            }
            if isRemoteTunnelActive && remoteTunnelURL != nil {
                return "Ready · Cloudflare Link Active"
            }
            return "Ready to Connect"
        case .waitingForPhone(let attempt, let ip):
            return "Waiting for Phone (\(ip)) · #\(attempt)"
        case .launchingScrcpy(let serial):
            return "Launching Desktop (\(serial))..."
        case .running(let serial):
            return "Desktop Active · \(serial)"
        case .error(let message):
            return message
        }
    }

    func refreshEnvironment() async {
        detectedGatewayIP = await adbService.detectHotspotGatewayIP()
        if let adb = resolvedAdbPath,
           let devices = try? await adbService.listDevices(adbBinary: adb) {
            connectedDevices = devices
            if let serial = activeSerial {
                telemetry = await adbService.fetchBatteryTelemetry(adbBinary: adb, serial: serial)
            } else {
                telemetry = nil
            }
        }
    }

    func connectAndLaunch(startAppPackage: String? = nil) {
        useDeskModePlacement = false
        startWirelessConnectAndLaunch(startAppPackage: startAppPackage)
    }

    private func startWirelessConnectAndLaunch(startAppPackage: String? = nil) {
        guard !status.isBusy else { return }
        userInitiatedStop = false

        guard let adb = resolvedAdbPath else {
            let msg = "adb not found. Install android-platform-tools or set path in Settings."
            status = .error(msg)
            appendLog(.error, msg)
            return
        }

        guard let scrcpy = resolvedScrcpyPath else {
            let msg = "scrcpy not found. Place Intel scrcpy binary in /usr/local/bin or set path in Settings."
            status = .error(msg)
            appendLog(.error, msg)
            return
        }

        waitTask?.cancel()
        waitTask = Task { [weak self] in
            guard let self else { return }
            await self.runConnectionLoop(adbBinary: adb, scrcpyBinary: scrcpy, startAppPackage: startAppPackage)
        }
    }

    func launchOverUSBIfConnected() {
        guard !status.isBusy else { return }
        userInitiatedStop = false
        guard let scrcpy = resolvedScrcpyPath else {
            status = .error("scrcpy binary not found.")
            return
        }
        guard let usbDevice = connectedDevices.first(where: { $0.isReady && !$0.isWireless }) else {
            status = .error("No ready USB device detected.")
            return
        }
        startScrcpy(scrcpyBinary: scrcpy, serial: usbDevice.serial)
    }

    func launchPinnedApp(_ app: PinnedApp) {
        guard let scrcpy = resolvedScrcpyPath, let serial = activeSerial else {
            connectAndLaunch(startAppPackage: app.packageName)
            return
        }
        if let existing = appProcesses[app.packageName], existing.isRunning {
            bringScrcpyToFront(pid: existing.pid)
            return
        }

        let args = config.buildScrcpyArguments(
            serial: serial,
            startAppPackage: app.packageName,
            windowTitleOverride: app.name
        )
        appendLog(.info, "Opening \(app.name) window...")
        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpy,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(.info, "[\(app.name)] \(line)")
                    }
                },
                onExit: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.appProcesses.removeValue(forKey: app.packageName)
                        self?.openAppNames.removeValue(forKey: app.packageName)
                    }
                }
            )
            appProcesses[app.packageName] = proc
            openAppNames[app.packageName] = app.name
            bringScrcpyToFront(pid: proc.pid)
            showFeedback("Opened \(app.name) window")
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func focusAppWindow(_ packageName: String) {
        if let proc = appProcesses[packageName], proc.isRunning {
            bringScrcpyToFront(pid: proc.pid)
        }
    }

    func launchMiniSidecar(app: PinnedApp? = nil) {
        guard let scrcpy = resolvedScrcpyPath, let serial = activeSerial else {
            if companionDeviceName != nil {
                showFeedback("Phone Mic over Wi-Fi needs Phase 2 uplink (or connect ADB)")
            } else {
                showFeedback("Connect phone first")
            }
            return
        }
        let key = app?.packageName ?? "__mini_sidecar__"
        let title = app.map { "\($0.name) (Mini)" } ?? "Mini Sidecar"
        if let existing = appProcesses[key], existing.isRunning {
            bringScrcpyToFront(pid: existing.pid)
            return
        }

        let origin = miniSidecarCornerOrigin()
        let args = config.buildScrcpyArguments(
            serial: serial,
            startAppPackage: app?.packageName,
            windowTitleOverride: title,
            miniSidecar: true,
            windowOrigin: origin
        )
        appendLog(.info, "Opening Mini Sidecar: \(title)")
        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpy,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(.info, "[Mini] \(line)")
                    }
                },
                onExit: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.appProcesses.removeValue(forKey: key)
                        self?.openAppNames.removeValue(forKey: key)
                    }
                }
            )
            appProcesses[key] = proc
            openAppNames[key] = title
            bringScrcpyToFront(pid: proc.pid)
            showFeedback("Opened \(title)")
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func lockAndVanish() {
        let adb = resolvedAdbPath
        let serial = activeSerial
        stopSession()
        sidebarController.close()

        Task {
            if let adb, let serial {
                await adbService.wakeOrSleepScreen(adbBinary: adb, serial: serial, wake: false)
                if serial.contains(":") {
                    await adbService.disconnect(adbBinary: adb, serial: serial)
                }
            }
            await refreshEnvironment()
        }
        appendLog(.info, "Lock & Vanish executed.")
        showFeedback("Locked phone & disconnected")
    }

    func launchDeskMode() {
        useDeskModePlacement = true
        if case .running = status {
            launchMiniSidecar(app: nil)
            showFeedback("Desk Mode active")
        } else {
            startWirelessConnectAndLaunch()
        }
    }

    func togglePrivacyShield() {
        isPrivacyShieldOn.toggle()
        if isPrivacyShieldOn {
            sidebarController.hide()
        }
        let pids = ([scrcpyProcess?.pid].compactMap { $0 }) + appProcesses.values.map(\.pid)
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { continue }
            if isPrivacyShieldOn {
                app.hide()
            } else {
                app.unhide()
                app.activate(options: [.activateAllWindows])
            }
        }
        showFeedback(isPrivacyShieldOn ? "Privacy Shield ON — DeX & alerts hidden" : "Privacy Shield OFF")
    }

    func closeAppWindow(_ packageName: String) {
        if let proc = appProcesses.removeValue(forKey: packageName) {
            proc.terminate()
        }
        openAppNames.removeValue(forKey: packageName)
    }

    func setAudioRoute(_ route: AudioRoute) {
        guard config.audioRoute != route else { return }
        config.audioRoute = route
        guard case .running(let serial) = status,
              let scrcpy = resolvedScrcpyPath,
              let proc = scrcpyProcess else {
            if activeSerial == nil {
                if route == .phone {
                    showFeedback("Phone audio stays on Phone")
                } else if companionDeviceName != nil {
                    showFeedback("Phone → Mac audio requires ADB/DeX (Mac → Phone works over Wi-Fi)")
                }
            }
            return
        }
        // Hot-restart main DeX window cleanly after the old process actually exits
        userInitiatedStop = true
        mainSessionID = nil
        scrcpyProcess = nil
        Task { @MainActor [weak self] in
            await proc.terminateAndWait(graceSeconds: 1.2)
            guard let self else { return }
            self.userInitiatedStop = false
            self.startScrcpy(scrcpyBinary: scrcpy, serial: serial)
            self.showFeedback("Audio switched to \(route.rawValue)")
        }
    }

    func refreshAudioDevices() {
        let inputs = AudioDevices.inputDevices()
        audioInputDevices = inputs
        audioMonitorOutputDevices = AudioDevices.outputDevices(includeLoopback: false)
        audioAllOutputDevices = AudioDevices.outputDevices(includeLoopback: true)
        if config.audioSourceKind == .blackhole {
            if selectedAudioInputID == nil || !inputs.contains(where: { $0.id == selectedAudioInputID }) {
                selectedAudioInputID = AudioDevices.preferredBlackHole()?.id ?? inputs.first?.id
            }
        } else if config.audioSourceKind == .microphone {
            if selectedAudioInputID == nil || !inputs.contains(where: { $0.id == selectedAudioInputID }) {
                selectedAudioInputID = AudioDevices.preferredMicrophone(from: inputs)?.id ?? inputs.first?.id
            }
        }
        updateAudioLoopGuard()
    }

    func selectAudioSourceKind(_ kind: AudioCaptureSourceKind) {
        guard config.audioSourceKind != kind else { return }
        config.audioSourceKind = kind
        isAudioTestToneActive = false
        refreshAudioDevices()
        if isMacAudioToPhoneActive {
            stopMacAudioToPhone()
            startMacAudioToPhone()
        }
    }

    func toggleAudioTestTone() {
        isAudioTestToneActive.toggle()
        if isMacAudioToPhoneActive {
            stopMacAudioToPhone()
            startMacAudioToPhone()
        } else if isAudioTestToneActive {
            startMacAudioToPhone()
        }
    }

    func setAudioMonitorEnabled(_ enabled: Bool) {
        config.audioMonitor = enabled
        if isMacAudioToPhoneActive && config.audioSourceKind == .blackhole && !isAudioTestToneActive {
            if enabled {
                let fmt = audioSource?.format ?? AudioStreamFormat()
                let mon = MonitorPlayback(format: fmt)
                mon.volume = Float(config.audioMonitorVolume)
                try? mon.start(deviceID: selectedMonitorOutputID)
                monitorPlayback = mon
            } else {
                monitorPlayback?.stop()
                monitorPlayback = nil
            }
        }
    }

    func setAudioMonitorVolume(_ vol: Double) {
        config.audioMonitorVolume = vol
        monitorPlayback?.volume = Float(vol)
    }

    func setAudioUpstreamOutputID(_ id: AudioDeviceID?) {
        selectedUpstreamOutputID = id
        updateAudioLoopGuard()
        if let info = activeAudioUpStream {
            restartUpstreamPlayer(info: info)
        }
    }

    func setAudioUpstreamVolume(_ vol: Double) {
        config.audioUpstreamVolume = vol
        upstreamPlayerBox.player?.volume = Float(vol)
    }

    func setDuplexAudioMode(_ newMode: AudioStreamMode) {
        audioMode = newMode
        audioProblem = nil
        updateAudioLoopGuard()
        if !isMacAudioToPhoneActive {
            startMacAudioToPhone()
            return
        }
        audioBridgeServer?.requestMode(newMode)
    }

    private func updateAudioLoopGuard() {
        let upTargetID = selectedUpstreamOutputID ?? AudioDevices.defaultOutput()
        var reason: String? = nil
        if !isAudioTestToneActive {
            if config.audioSourceKind == .system {
                let defaultOut = AudioDevices.defaultOutput()
                if upTargetID == defaultOut && !audioMonitorOutputDevices.isEmpty {
                    reason = "Playing phone audio to Default Output while capturing Screen Recording creates a feedback loop. Pick BlackHole 2ch (or switch Capture Source to BlackHole 2ch)."
                }
            } else if config.audioSourceKind == .blackhole, let capID = selectedAudioInputID, capID == upTargetID {
                reason = "Phone audio cannot output to the same BlackHole device being captured. Pick Mac Speakers for Upstream Output."
            }
        }
        audioLoopWarning = reason
        audioBridgeServer?.setUpBlockedReason(reason)
    }

    private func restartUpstreamPlayer(info: AudioUpStreamInfo) {
        upstreamPlayerBox.player?.stop()
        upstreamPlayerBox.player = nil
        let player = UpstreamPlayer(sampleRate: info.sampleRate, channels: info.channels, targetMs: 60)
        player.volume = Float(config.audioUpstreamVolume)
        player.onLevel = { [weak self] lvl in
            Task { @MainActor [weak self] in self?.audioUpLevel = lvl }
        }
        do {
            try player.start(deviceID: selectedUpstreamOutputID)
            upstreamPlayerBox.player = player
        } catch {
            audioProblem = error.localizedDescription
            appendLog(.error, "Upstream player failed: \(error.localizedDescription)")
        }
    }

    func toggleMacAudioToPhone() {
        if isMacAudioToPhoneActive {
            stopMacAudioToPhone()
        } else {
            startMacAudioToPhone()
        }
    }

    private func startMacAudioToPhone() {
        refreshAudioDevices()
        audioProblem = nil

        if config.audioPreferUSB, let adb = resolvedAdbPath, let serial = activeSerial {
            Task {
                _ = try? await ProcessRunner.run(
                    executable: adb,
                    arguments: ["-s", serial, "reverse", "tcp:\(AudioProto.port)", "tcp:\(AudioProto.port)"]
                )
            }
        }

        let source: any AudioSource
        if isAudioTestToneActive {
            source = TestToneSource()
        } else {
            switch config.audioSourceKind {
            case .blackhole:
                guard let bhID = selectedAudioInputID ?? AudioDevices.preferredBlackHole()?.id else {
                    let msg = AudioCaptureError.missingBlackHole.localizedDescription
                    audioProblem = msg
                    showFeedback(msg)
                    appendLog(.error, msg)
                    return
                }
                selectedAudioInputID = bhID
                source = DeviceCapture(deviceID: bhID, blockFrames: 480, mono: false, content: "loopback")
            case .microphone:
                guard let micID = selectedAudioInputID ?? AudioDevices.preferredMicrophone()?.id else {
                    audioProblem = "No microphone input device found."
                    showFeedback(audioProblem!)
                    return
                }
                selectedAudioInputID = micID
                source = DeviceCapture(deviceID: micID, blockFrames: 480, mono: true, content: "mic")
            case .system:
                source = SystemAudioCapture()
            }
        }

        let server = AudioBridgeServer(tokenProvider: { [companionServer] in
            companionServer.pairingToken
        }, format: source.format)
        hadAudioClient = false
        server.onClientsChanged = { [weak self] clients in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasEmpty = self.macAudioClients.isEmpty
                self.macAudioClients = clients
                if !clients.isEmpty {
                    self.hadAudioClient = true
                    if wasEmpty, let c = clients.first {
                        let ppm = Int(((c.speed - 1.0) * 1_000_000).rounded())
                        let via = c.isUSB ? "USB" : "Wi-Fi"
                        self.appendLog(.success, "Audio client \(c.name) connected via \(via) (buf \(c.bufferMs)ms, RTT \(String(format: "%.1f", c.rttMs))ms, drift \(ppm)ppm)")
                    }
                    if self.audioMode.up != .off {
                        self.audioBridgeServer?.requestMode(self.audioMode)
                    }
                } else if self.hadAudioClient && self.isMacAudioToPhoneActive {
                    self.appendLog(.info, "Audio client disconnected — auto-pausing audio engine.")
                    self.stopMacAudioToPhone()
                }
            }
        }
        server.onUpStreamStarted = { [weak self] info in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeAudioUpStream = info
                self.restartUpstreamPlayer(info: info)
                self.appendLog(.success, "Phone \(info.source.title) streaming to Mac (\(info.sampleRate) Hz, \(info.channels)ch)")
            }
        }
        server.onUpStreamStopped = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.upstreamPlayerBox.player?.stop()
                self.upstreamPlayerBox.player = nil
                self.activeAudioUpStream = nil
                self.audioUpLevel = 0
            }
        }
        let box = self.upstreamPlayerBox
        server.onUpAudio = { pcm in
            box.push(pcm)
        }
        server.onRefused = { [weak self] _, reason in
            Task { @MainActor [weak self] in
                self?.audioProblem = reason
                self?.appendLog(.warning, "Audio refused: \(reason)")
            }
        }
        server.onError = { [weak self] err in
            Task { @MainActor [weak self] in
                self?.audioProblem = err
                self?.appendLog(.warning, err)
            }
        }

        var monitor: MonitorPlayback? = nil
        if !isAudioTestToneActive && config.audioSourceKind == .blackhole && config.audioMonitor {
            let m = MonitorPlayback(format: source.format)
            m.volume = Float(config.audioMonitorVolume)
            monitor = m
        }

        source.onBlock = { [weak server, weak monitor] pcm in
            server?.broadcast(pcm)
            monitor?.push(pcm)
        }
        source.onLevel = { [weak self] lvl in
            Task { @MainActor [weak self] in self?.audioDownLevel = lvl }
        }
        source.onFailure = { [weak self] error in
            Task { @MainActor [weak self] in
                self?.audioProblem = error.localizedDescription
                self?.appendLog(.error, error.localizedDescription)
                self?.showFeedback(error.localizedDescription)
                self?.stopMacAudioToPhone()
            }
        }

        server.start()
        do {
            try source.start()
            server.format = source.format
            if let monitor {
                try? monitor.start(deviceID: selectedMonitorOutputID)
            }
            audioBridgeServer = server
            audioSource = source
            systemAudioCapture = source as? SystemAudioCapture
            monitorPlayback = monitor
            isMacAudioToPhoneActive = true
            updateAudioLoopGuard()
            if companionDeviceName != nil {
                companionServer.sendMacAudioStream(enabled: true, port: AudioProto.port)
            }
            let srcLabel = isAudioTestToneActive ? "440 Hz Test Tone" : config.audioSourceKind.title
            appendLog(.info, "Audio Engine started (\(srcLabel)) on TCP :\(AudioProto.port)")
            showFeedback("Audio active · \(srcLabel)")
        } catch {
            server.stop()
            audioProblem = error.localizedDescription
            appendLog(.error, error.localizedDescription)
            showFeedback(error.localizedDescription)
        }
    }

    private func stopMacAudioToPhone() {
        upstreamPlayerBox.player?.stop()
        upstreamPlayerBox.player = nil
        activeAudioUpStream = nil
        monitorPlayback?.stop()
        monitorPlayback = nil
        audioSource?.stop()
        audioSource = nil
        systemAudioCapture = nil
        audioBridgeServer?.stop()
        audioBridgeServer = nil
        macAudioClients = []
        audioDownLevel = 0
        audioUpLevel = 0
        isAudioTestToneActive = false
        if isMacAudioToPhoneActive {
            isMacAudioToPhoneActive = false
            companionServer.sendMacAudioStream(enabled: false, port: AudioProto.port)
            appendLog(.info, "Stopped Audio Engine")
            showFeedback("Audio Engine stopped")
        }
    }

    func togglePhoneMic() {
        if isPhoneMicActive, let proc = micProcess {
            proc.terminate()
            micProcess = nil
            isPhoneMicActive = false
            showFeedback("Switched to Mac Mic")
            return
        }

        guard let scrcpy = resolvedScrcpyPath, let serial = activeSerial else {
            if companionDeviceName != nil {
                showFeedback("Phone Mic over Wi-Fi needs Phase 2 uplink (or connect ADB)")
            } else {
                showFeedback("Connect phone first")
            }
            return
        }

        let args = config.buildMicStreamArguments(serial: serial)
        appendLog(.info, "Starting Phone Mic stream...")
        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpy,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(.info, "[Mic] \(line)")
                    }
                },
                onExit: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.micProcess = nil
                        self?.isPhoneMicActive = false
                    }
                }
            )
            micProcess = proc
            isPhoneMicActive = true
            showFeedback("Streaming Phone Mic → Mac")
        } catch {
            appendLog(.error, error.localizedDescription)
            showFeedback("Could not start Phone Mic")
        }
    }

    func toggleVoiceMemo() {
        if isRecordingVoiceMemo, let proc = voiceMemoProcess {
            let savedURL = voiceMemoURL
            voiceMemoProcess = nil
            voiceMemoURL = nil
            isRecordingVoiceMemo = false
            Task { @MainActor [weak self] in
                await proc.terminateAndWait(graceSeconds: 1.5)
                guard let self else { return }
                if let savedURL, FileManager.default.fileExists(atPath: savedURL.path) {
                    self.appendLog(.success, "Saved voice memo → ~/Downloads/\(savedURL.lastPathComponent)")
                    self.showFeedback("Saved \(savedURL.lastPathComponent)")
                    NSWorkspace.shared.activateFileViewerSelecting([savedURL])
                } else {
                    self.showFeedback("Voice memo stopped")
                }
            }
            return
        }

        guard let scrcpy = resolvedScrcpyPath, let serial = activeSerial else {
            if companionDeviceName != nil {
                showFeedback("Phone Mic over Wi-Fi needs Phase 2 uplink (or connect ADB)")
            } else {
                showFeedback("Connect phone first")
            }
            return
        }

        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let outURL = downloads.appendingPathComponent("S22-Voice-\(formatter.string(from: Date())).opus")
        let args = config.buildVoiceMemoArguments(serial: serial, outputURL: outURL)

        appendLog(.info, "Recording voice memo → \(outURL.lastPathComponent)")
        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpy,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(.info, "[Voice] \(line)")
                    }
                },
                onExit: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.voiceMemoProcess = nil
                        self?.isRecordingVoiceMemo = false
                    }
                }
            )
            voiceMemoProcess = proc
            voiceMemoURL = outURL
            isRecordingVoiceMemo = true
            showFeedback("Recording voice memo...")
        } catch {
            appendLog(.error, error.localizedDescription)
            showFeedback("Could not start voice memo")
        }
    }

    func enableWirelessViaUSB() async {
        guard let adb = resolvedAdbPath else {
            status = .error("adb binary not found.")
            return
        }

        appendLog(.info, "Enabling ADB TCP/IP on port \(config.port)...")
        do {
            let result = try await adbService.enableTCPIP(adbBinary: adb, port: config.port)
            let trimmed = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if result.exitCode == 0 {
                appendLog(.success, trimmed.isEmpty ? "Wireless ADB enabled on port \(config.port). You can unplug USB now." : trimmed)
                showFeedback("Wireless ADB enabled—safe to unplug USB")
                await refreshEnvironment()
            } else {
                appendLog(.error, trimmed.isEmpty ? "Failed to enable wireless ADB. Is USB plugged in?" : trimmed)
                status = .error("Plug in phone via USB & allow debugging first.")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
            status = .error(error.localizedDescription)
        }
    }

    func stopSession() {
        userInitiatedStop = true
        waitTask?.cancel()
        waitTask = nil
        telemetryTask?.cancel()
        telemetryTask = nil
        notificationTask?.cancel()
        notificationTask = nil
        sidebarSyncTask?.cancel()
        sidebarSyncTask = nil
        sidebarController.close()
        scrollZoomService.stop()
        autoFitWatcher.stop()

        if let proc = scrcpyProcess {
            appendLog(.info, "Stopping scrcpy session...")
            proc.terminate()
            scrcpyProcess = nil
        }
        if let proc = micProcess {
            proc.terminate()
            micProcess = nil
        }
        isPhoneMicActive = false
        if let proc = voiceMemoProcess {
            proc.terminate()
            voiceMemoProcess = nil
        }
        isRecordingVoiceMemo = false
        for (_, proc) in appProcesses {
            proc.terminate()
        }
        appProcesses.removeAll()
        openAppNames.removeAll()

        if let adb = resolvedAdbPath, let serial = activeSerial {
            Task {
                await adbService.refreshPhoneDisplayUI(adbBinary: adb, serial: serial)
            }
        }

        if case .error = status {
            return
        }
        status = .idle
    }

    func sendFiles(_ urls: [URL], remoteDir: String? = nil) async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else {
            // No ADB (no cable / DeX not running): fall back to the companion app over Wi-Fi.
            if companionDeviceName != nil {
                await sendFilesViaCompanion(urls)
            } else {
                showFeedback("Connect phone (DeX or companion app) to send files")
            }
            return
        }
        let targetDir = remoteDir ?? (showFiles ? currentRemotePath : "/sdcard/Download")
        var sentCount = 0
        var installedCount = 0
        for url in urls {
            do {
                if url.pathExtension.lowercased() == "apk" {
                    showFeedback("Installing \(url.lastPathComponent)...")
                    let res = try await adbService.installAPK(adbBinary: adb, serial: serial, apkURL: url)
                    if res.exitCode == 0 {
                        installedCount += 1
                        appendLog(.success, "Installed APK: \(url.lastPathComponent)")
                    } else {
                        appendLog(.error, "APK install failed: \(res.output)")
                    }
                } else {
                    let res = try await adbService.pushFile(adbBinary: adb, serial: serial, localURL: url, remoteDir: targetDir)
                    if res.exitCode == 0 {
                        sentCount += 1
                        var isDir: ObjCBool = false
                        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                        let cleanDir = targetDir.hasSuffix("/") ? String(targetDir.dropLast()) : targetDir
                        let destPath = "\(cleanDir)/\(url.lastPathComponent)"
                        companionServer.sendFileReceived(
                            name: url.lastPathComponent,
                            remotePath: destPath,
                            isDirectory: isDir.boolValue
                        )
                        appendLog(.success, "Sent \(url.lastPathComponent) → \(targetDir)/")
                    } else {
                        appendLog(.error, "Failed to send \(url.lastPathComponent): \(res.output)")
                    }
                }
            } catch {
                appendLog(.error, error.localizedDescription)
            }
        }
        if installedCount > 0 {
            let msg = "Installed \(installedCount) APK\(installedCount == 1 ? "" : "s") on Samsung Galaxy"
            showFeedback(msg)
            Task {
                await notificationBridge.postMacNotification(
                    title: "GalaxDeck",
                    body: msg,
                    identifier: "galaxdeck-apk-\(UUID().uuidString)"
                )
            }
        } else if sentCount > 0 {
            let msg = "Sent \(sentCount) file\(sentCount == 1 ? "" : "s") → Phone \(targetDir)/"
            showFeedback(msg)
            Task {
                await notificationBridge.postMacNotification(
                    title: "File Sent to Samsung Galaxy",
                    body: "Saved in \(targetDir)/ (My Files → Downloads)",
                    identifier: "galaxdeck-send-\(UUID().uuidString)"
                )
            }
            if showFiles {
                await loadRemoteFiles(path: currentRemotePath)
            }
        }
    }

    /// Mac -> phone without ADB: announce each file over the companion WebSocket; the phone
    /// pulls it from BinaryDropServer and saves it to Download/GalaxDeck.
    func sendFilesViaCompanion(_ urls: [URL]) async {
        guard let dropServer = binaryDropServer, companionDeviceName != nil else {
            showFeedback("Companion app not connected")
            return
        }
        var offered = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }

            var fileURL = url
            var deleteAfter = false
            if isDir.boolValue {
                // Folders travel as a zip.
                let zipURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("GalaxDeck-\(UUID().uuidString.prefix(8))", isDirectory: true)
                try? FileManager.default.createDirectory(at: zipURL, withIntermediateDirectories: true)
                let dest = zipURL.appendingPathComponent("\(url.lastPathComponent).zip")
                let res = try? await ProcessRunner.run(
                    executable: "/usr/bin/ditto",
                    arguments: ["-c", "-k", "--sequesterRsrc", "--keepParent", url.path, dest.path]
                )
                guard res?.exitCode == 0 else {
                    appendLog(.error, "Could not zip folder \(url.lastPathComponent)")
                    continue
                }
                fileURL = dest
                deleteAfter = true
            }

            let size = ((try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.size] as? NSNumber)?.int64Value ?? 0
            let mime = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let offerId = dropServer.registerOffer(url: fileURL, deleteAfterTransfer: deleteAfter)
            pendingCompanionOffers[offerId] = fileURL.lastPathComponent
            companionServer.sendFileOffer(offerId: offerId, name: fileURL.lastPathComponent, size: size, mimeType: mime)
            appendLog(.info, "Offered \(fileURL.lastPathComponent) (\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))) to phone over Wi-Fi")
            offered += 1
        }
        if offered > 0 {
            showFeedback("Sending \(offered) file\(offered == 1 ? "" : "s") over Wi-Fi...")
        }
    }

    func pickAndSendFiles(remoteDir: String = "/sdcard/Download") {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.level = .floating
        panel.prompt = "Send to Phone"
        panel.begin { [weak self] response in
            guard response == .OK, !panel.urls.isEmpty, let self else { return }
            let urls = panel.urls
            Task { @MainActor in
                await self.sendFiles(urls, remoteDir: remoteDir)
            }
        }
    }

    func cachePreviewFile(_ item: RemoteFileItem) async -> URL? {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return nil }
        let cacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("GalaxDeckPreview", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let expected = cacheDir.appendingPathComponent(item.name)
        if FileManager.default.fileExists(atPath: expected.path) {
            return expected
        }
        return try? await adbService.pullFile(
            adbBinary: adb,
            serial: serial,
            remotePath: item.fullPath,
            destinationDir: cacheDir
        )
    }

    func captureInstantScreenshot() async {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

        // 1. Prefer capturing the live Samsung DeX (scrcpy) window on macOS
        if let proc = scrcpyProcess, proc.isRunning,
           let windowID = findWindowID(forPID: proc.pid) {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let destURL = downloads.appendingPathComponent("S22-DeX-\(formatter.string(from: Date())).png")

            let res = try? await ProcessRunner.run(
                executable: "/usr/sbin/screencapture",
                arguments: ["-o", "-x", "-l", "\(windowID)", destURL.path]
            )
            if res?.exitCode == 0, let image = NSImage(contentsOf: destURL) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([image])
                appendLog(.success, "Captured DeX window → \(destURL.lastPathComponent)")
                screenshotOverlay.show(image: image, fileURL: destURL)
                return
            }
        }

        // 2. Fallback: capture phone display via ADB if DeX window isn't active
        guard let adb = resolvedAdbPath, let serial = activeSerial else {
            showFeedback("Connect phone first")
            return
        }

        do {
            if let captured = try await adbService.captureLiveScreenshot(
                adbBinary: adb,
                serial: serial,
                destinationDir: downloads
            ), let image = NSImage(data: captured.pngData) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([image])
                appendLog(.success, "Captured phone screen → \(captured.url.lastPathComponent)")
                screenshotOverlay.show(image: image, fileURL: captured.url)
            } else {
                showFeedback("Could not capture screenshot")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
            showFeedback("Screenshot failed")
        }
    }

    private func findWindowID(forPID pid: Int32) -> CGWindowID? {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var bestWindowID: CGWindowID?
        var bestArea: Double = 0

        for info in list {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? Int32,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double,
                  let height = bounds["Height"] as? Double,
                  width >= 200, height >= 200 else {
                continue
            }

            let area = width * height
            let name = (info[kCGWindowName as String] as? String) ?? ""
            if name.contains("Samsung DeX") || name.contains("Samsung Galaxy") {
                return windowID
            }
            if area > bestArea {
                bestArea = area
                bestWindowID = windowID
            }
        }
        return bestWindowID
    }

    func loadRemoteFiles(path: String? = nil) async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let target = path ?? currentRemotePath
        currentRemotePath = target
        isLoadingFiles = true
        defer { isLoadingFiles = false }

        do {
            remoteFiles = try await adbService.listRemoteDirectory(adbBinary: adb, serial: serial, path: target)
        } catch {
            appendLog(.error, "Failed to list \(target): \(error.localizedDescription)")
        }
    }

    func downloadRemoteFile(_ item: RemoteFileItem) async {
        guard !item.isDirectory, let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

        do {
            if let saved = try await adbService.pullFile(
                adbBinary: adb,
                serial: serial,
                remotePath: item.fullPath,
                destinationDir: downloads
            ) {
                appendLog(.success, "Downloaded \(item.name) → Downloads")
                showFeedback("Saved \(item.name) to Downloads")
                NSWorkspace.shared.activateFileViewerSelecting([saved])
            } else {
                showFeedback("Failed to download \(item.name)")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func deleteRemoteFile(_ item: RemoteFileItem) async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        do {
            let res = try await adbService.deleteRemoteFile(adbBinary: adb, serial: serial, remotePath: item.fullPath)
            if res.exitCode == 0 {
                appendLog(.info, "Deleted \(item.fullPath)")
                await loadRemoteFiles(path: currentRemotePath)
            } else {
                showFeedback("Could not delete \(item.name)")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func wakePhoneScreen(_ wake: Bool) async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        await adbService.wakeOrSleepScreen(adbBinary: adb, serial: serial, wake: wake)
    }

    func sendMediaKey(_ keycode: String) async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        await adbService.sendKeyEvent(adbBinary: adb, serial: serial, keycode: keycode)
    }

    func snapAndroidWindow(_ snap: AndroidWindowSnap) {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            let ok = await adbService.snapActiveDexWindow(adbBinary: adb, serial: serial, snap: snap)
            self.showFeedback(ok ? "Android window → \(snap.rawValue)" : "No active DeX window found")
        }
    }

    func forceTopAndroidWindowResizable() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            let ok = await adbService.forceTopDexTaskResizable(adbBinary: adb, serial: serial)
            self.showFeedback(ok ? "Unlocked freeform resize" : "No active DeX window")
        }
    }

    func pullPhoneAppToDex() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            let ok = await adbService.pullPhoneAppToDex(adbBinary: adb, serial: serial)
            self.showFeedback(ok ? "Pulled phone app to DeX" : "No phone app to pull")
        }
    }

    func zoomDex(zoomIn: Bool) {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            let displayID: Int?
            if let cached = cachedDexDisplayID {
                displayID = cached
            } else {
                let info = await adbService.inspectDisplayTasks(adbBinary: adb, serial: serial)
                cachedDexDisplayID = info.dexDisplayID
                displayID = info.dexDisplayID
            }
            guard let id = displayID else { return }
            _ = await adbService.zoomDexDisplay(adbBinary: adb, serial: serial, displayID: id, zoomIn: zoomIn)
        }
    }

    func adjustLiveDexDPI(delta: Int) {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let next = min(max((liveDexDPI == 0 ? config.dpi : liveDexDPI) + delta, 100), 320)
        liveDexDPI = next
        Task {
            let ok = await adbService.setDisplayDensity(adbBinary: adb, serial: serial, dpi: next)
            if ok {
                self.showFeedback("DeX DPI → \(next)")
            }
        }
    }

    func toggleAndroidWindowBlur() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        isAndroidBlurDisabled.toggle()
        let disabled = isAndroidBlurDisabled
        Task {
            await adbService.setWindowBlurDisabled(adbBinary: adb, serial: serial, disabled: disabled)
            self.showFeedback(disabled ? "Android blur disabled (faster)" : "Android blur restored")
        }
    }

    func openMacDownloadsFolder() {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        NSWorkspace.shared.open(downloads)
    }

    func revealReceivedFile(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openPhysicalKeyboardSettings() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            _ = try? await ProcessRunner.run(
                executable: adb,
                arguments: ["-s", serial, "shell", "am", "start", "-a", "android.settings.HARD_KEYBOARD_SETTINGS"]
            )
            self.showFeedback("Opened Physical Keyboard settings on phone")
        }
    }

    func fixPhoneUIAndGestures() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        Task {
            await adbService.refreshPhoneDisplayUI(adbBinary: adb, serial: serial)
            self.showFeedback("Refreshed phone UI & gestures")
        }
    }

    func createRemoteFolder(named name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let base = currentRemotePath.hasSuffix("/") ? String(currentRemotePath.dropLast()) : currentRemotePath
        let newPath = "\(base)/\(trimmed)"
        do {
            let res = try await adbService.createRemoteDirectory(adbBinary: adb, serial: serial, path: newPath)
            if res.exitCode == 0 {
                await loadRemoteFiles(path: currentRemotePath)
            } else {
                showFeedback("Could not create folder")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func renameRemoteItem(_ item: RemoteFileItem, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != item.name, let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let parent = URL(fileURLWithPath: item.fullPath).deletingLastPathComponent().path
        let newPath = "\(parent)/\(trimmed)"
        do {
            let res = try await adbService.renameRemoteItem(adbBinary: adb, serial: serial, oldPath: item.fullPath, newPath: newPath)
            if res.exitCode == 0 {
                await loadRemoteFiles(path: currentRemotePath)
            } else {
                showFeedback("Could not rename \(item.name)")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func togglePhoneDarkMode() async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        phoneDarkMode.toggle()
        await adbService.setDarkMode(adbBinary: adb, serial: serial, enabled: phoneDarkMode)
        showFeedback("Phone Dark Mode \(phoneDarkMode ? "ON" : "OFF")")
    }

    func togglePhoneDND() async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        phoneDND.toggle()
        await adbService.setDoNotDisturb(adbBinary: adb, serial: serial, enabled: phoneDND)
        showFeedback("Phone Do Not Disturb \(phoneDND ? "ON" : "OFF")")
    }

    func copyMCPToken() {
        if mcpServer == nil {
            startMCPServer()
        }
        guard let token = mcpServer?.authToken else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(token, forType: .string)
        showFeedback("Copied MCP Bearer token")
    }

    func copyWebDAVPassword() {
        if webdavServer == nil {
            startWebDAVServer()
        }
        guard let pass = webdavServer?.password else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pass, forType: .string)
        showFeedback("Copied Finder WebDAV password (user: \(WebDAVServerService.username))")
    }

    func installFinderQuickAction() {
        let adb = resolvedAdbPath ?? "/usr/local/bin/adb"
        do {
            try FinderQuickActionService.install(adbPath: adb)
            finderQuickActionInstalled = FinderQuickActionService.isInstalled
            showFeedback("Installed Finder Quick Action")
            appendLog(.success, "Installed ~/Library/Services/Send to Samsung Galaxy.workflow")
        } catch {
            appendLog(.error, "Quick Action install failed: \(error.localizedDescription)")
            showFeedback("Could not install Quick Action")
        }
    }

    func pushClipboardToPhone() {
        guard let text = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            showFeedback("Mac clipboard is empty")
            return
        }
        guard companionDeviceName != nil else {
            showFeedback("Connect Companion app first")
            return
        }
        companionServer.sendSharePayload(kind: "CLIPBOARD", content: text)
        showFeedback("Pushed clipboard to Samsung Galaxy")
    }

    func mountInFinder() {
        guard activeSerial != nil else {
            showFeedback("Connect phone first")
            return
        }
        if webdavServer == nil && config.enableWebDAVMount {
            startWebDAVServer()
        }
        guard let pass = webdavServer?.password else {
            showFeedback("Enable WebDAV mount in Settings first")
            return
        }
        Task {
            let script = "mount volume \"http://127.0.0.1:\(WebDAVServerService.port)\" as user name \"\(WebDAVServerService.username)\" with password \"\(pass)\""
            let res = try? await ProcessRunner.run(executable: "/usr/bin/osascript", arguments: ["-e", script])
            if res?.exitCode == 0 {
                showFeedback("Mounted Samsung Galaxy in Finder")
                appendLog(.success, "Mounted WebDAV volume http://127.0.0.1:\(WebDAVServerService.port)")
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pass, forType: .string)
                showFeedback("Use Finder ⌘K → http://127.0.0.1:\(WebDAVServerService.port) (password copied)")
            }
        }
    }

    func copyClipboardHistoryItem(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        showFeedback("Copied snippet to clipboard")
    }

    func pullLatestScreenshot() async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else {
            showFeedback("Connect phone first")
            return
        }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

        do {
            if let savedPath = try await adbService.pullLatestScreenshot(
                adbBinary: adb,
                serial: serial,
                destinationDir: downloads
            ) {
                let fileURL = URL(fileURLWithPath: savedPath)
                appendLog(.success, "Pulled screenshot → \(fileURL.lastPathComponent)")
                showFeedback("Saved \(fileURL.lastPathComponent) to Downloads")
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            } else {
                showFeedback("No screenshots found on phone")
            }
        } catch {
            appendLog(.error, error.localizedDescription)
            showFeedback("Failed to pull screenshot")
        }
    }

    func openClipboardURLOnPhone() async {
        guard let adb = resolvedAdbPath, let serial = activeSerial else {
            showFeedback("Connect phone first")
            return
        }
        guard let raw = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            showFeedback("Copy an http/https link to clipboard first")
            return
        }

        do {
            let res = try await adbService.openURL(adbBinary: adb, serial: serial, url: raw)
            if res.exitCode == 0 {
                appendLog(.success, "Opened URL on phone: \(raw)")
                showFeedback("Opened link on Samsung Galaxy")
            } else {
                appendLog(.error, res.output)
            }
        } catch {
            appendLog(.error, error.localizedDescription)
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItemService.setEnabled(enabled)
            config.launchAtLogin = enabled
            showFeedback(enabled ? "Launch at Login enabled" : "Launch at Login disabled")
        } catch {
            config.launchAtLogin = LoginItemService.isEnabled
            appendLog(.error, "Login item error: \(error.localizedDescription)")
            showFeedback("Could not update Launch at Login")
        }
    }

    func setAutoConnectOnHotspot(_ enabled: Bool) {
        config.autoConnectOnHotspot = enabled
        startHotspotMonitorIfNeeded()
    }

    func applyOneUI8OptimalPreset() {
        config.applyOneUI8Optimal()
        showFeedback("Applied One UI 8 Optimal (1080p · H.265 · 60fps · Flex)")
    }

    func applyAndroidPointerTuning() {
        guard let adb = resolvedAdbPath, let serial = activeSerial else { return }
        let speed = config.androidPointerSpeed
        let scroll = config.androidScrollSpeed
        Task {
            await adbService.setAndroidPointerTuning(adbBinary: adb, serial: serial, speed: speed, scrollSpeed: scroll)
        }
    }

    func copyCommandToClipboard() {
        let bin = resolvedScrcpyPath ?? "scrcpy"
        let cmd = config.previewCommand(scrcpyBinary: bin, serial: activeSerial)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        showFeedback("Copied scrcpy command")
    }

    func clearLogs() {
        logs.removeAll()
    }

    private func runConnectionLoop(
        adbBinary: String,
        scrcpyBinary: String,
        startAppPackage: String? = nil
    ) async {
        var attempt = 0
        var refusedStreak = 0
        appendLog(.info, "Starting wireless connection loop...")

        while !Task.isCancelled {
            attempt += 1
            if let gw = await adbService.detectHotspotGatewayIP() {
                detectedGatewayIP = gw
            }
            let targetIP = effectiveTargetIP
            status = .waitingForPhone(attempt: attempt, targetIP: targetIP)

            do {
                let devices = try await adbService.listDevices(adbBinary: adbBinary)
                connectedDevices = devices

                if let readyWireless = devices.first(where: { $0.isReady && $0.isWireless }) {
                    if config.displayMode == .virtualDesktop && startAppPackage == nil {
                        await adbService.prepareCleanDexSession(adbBinary: adbBinary, serial: readyWireless.serial)
                    }
                    onWirelessConnected(ip: targetIP, adbBinary: adbBinary, serial: readyWireless.serial)
                    startScrcpy(scrcpyBinary: scrcpyBinary, serial: readyWireless.serial, startAppPackage: startAppPackage)
                    return
                }

                // Phone already plugged in via USB: re-enable wireless ADB right away, no prompt.
                if devices.contains(where: { $0.isReady && !$0.isWireless }) {
                    appendLog(.info, "USB device detected while waiting. Re-enabling wireless ADB...")
                    if let serial = await recoverWirelessViaUSB(adbBinary: adbBinary) {
                        if config.displayMode == .virtualDesktop && startAppPackage == nil {
                            await adbService.prepareCleanDexSession(adbBinary: adbBinary, serial: serial)
                        }
                        onWirelessConnected(ip: effectiveTargetIP, adbBinary: adbBinary, serial: serial)
                        startScrcpy(scrcpyBinary: scrcpyBinary, serial: serial, startAppPackage: startAppPackage)
                        return
                    }
                }

                // Stale-Socket Auto-Cleaner: drop offline/dead wireless entries before reconnecting
                for stale in devices where !stale.isReady && stale.isWireless {
                    appendLog(.info, "Clearing stale socket \(stale.serial)...")
                    await adbService.disconnect(adbBinary: adbBinary, serial: stale.serial)
                }

                let ts = self.config.tailscaleIP.trimmingCharacters(in: .whitespacesAndNewlines)
                let candidates = [targetIP, ts].filter { !$0.isEmpty }
                var targetRefused = false
                for ip in candidates {
                    let connectRes = try await adbService.connect(adbBinary: adbBinary, ip: ip, port: config.port)
                    let output = connectRes.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !output.isEmpty, attempt == 1 || output.contains("connected") {
                        appendLog(.info, output)
                    }
                    if ip == targetIP, output.localizedCaseInsensitiveContains("refused") {
                        targetRefused = true
                    }
                }

                let updatedDevices = try await adbService.listDevices(adbBinary: adbBinary)
                connectedDevices = updatedDevices

                if let readyWireless = updatedDevices.first(where: { $0.isReady && $0.isWireless }) {
                    if config.displayMode == .virtualDesktop && startAppPackage == nil {
                        await adbService.prepareCleanDexSession(adbBinary: adbBinary, serial: readyWireless.serial)
                    }
                    onWirelessConnected(ip: targetIP, adbBinary: adbBinary, serial: readyWireless.serial)
                    startScrcpy(scrcpyBinary: scrcpyBinary, serial: readyWireless.serial, startAppPackage: startAppPackage)
                    return
                }

                // "Connection refused" = phone answers on the network but adbd is not in TCP
                // mode (typically after a phone restart). Only USB can turn it back on.
                refusedStreak = targetRefused ? refusedStreak + 1 : 0
                if refusedStreak >= 2 {
                    appendLog(.warning, "\(targetIP) refuses ADB on port \(config.port): wireless ADB is off (phone restarted?).")
                    guard await promptForUSBRecovery(ip: targetIP), !Task.isCancelled else {
                        dismissedUSBPromptGateway = detectedGatewayIP ?? targetIP
                        let msg = "Wireless ADB is off on the phone. Plug USB, then Connect again."
                        appendLog(.warning, msg)
                        status = .error(msg)
                        return
                    }
                    if let serial = await recoverWirelessViaUSB(adbBinary: adbBinary) {
                        onWirelessConnected(ip: effectiveTargetIP, adbBinary: adbBinary, serial: serial)
                        startScrcpy(scrcpyBinary: scrcpyBinary, serial: serial, startAppPackage: startAppPackage)
                        return
                    }
                    if !Task.isCancelled, case .error = status { return }
                    refusedStreak = 0
                }
            } catch {
                appendLog(.warning, "Attempt #\(attempt): \(error.localizedDescription)")
            }

            do {
                try await Task.sleep(for: .seconds(config.retryIntervalSeconds))
            } catch {
                break
            }
        }

        if status.isBusy {
            status = .idle
            appendLog(.info, "Connection wait cancelled.")
        }
    }

    /// Banner notification + modal dialog asking the user to plug the phone via USB.
    /// Returns true when the user clicked OK.
    private func promptForUSBRecovery(ip: String) async -> Bool {
        await notificationBridge.requestPermissionIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = "GalaxDeck can't reach your phone"
        content.body = "Wireless ADB is off on \(ip) (phone restarted?). Plug the phone in via USB and click OK in GalaxDeck."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "galaxdeck.usb-recovery", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)

        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Plug your phone in via USB"
        alert.informativeText = """
        The phone answers at \(ip) but wireless ADB is turned off. This happens after the phone restarts.

        1. Connect the phone with a USB cable.
        2. Accept "Allow USB debugging" on the phone if asked.
        3. Click OK. GalaxDeck will run "adb tcpip \(config.port)", find the phone's address, save it and launch DeX.
        You can unplug the cable once DeX is open.
        """
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["galaxdeck.usb-recovery"])
        return response == .alertFirstButtonReturn
    }

    /// Waits for a USB device, runs `adb tcpip`, resolves the phone's current IP, connects
    /// wirelessly and saves the address. Returns the wireless serial on success.
    private func recoverWirelessViaUSB(adbBinary: String, waitSeconds: Int = 45) async -> String? {
        let port = config.port
        var usbSerial: String?
        var warnedUnauthorized = false
        var tick = 0

        while usbSerial == nil, tick < waitSeconds, !Task.isCancelled {
            tick += 1
            status = .waitingForPhone(attempt: tick, targetIP: "USB cable")
            let devices = (try? await adbService.listDevices(adbBinary: adbBinary)) ?? []
            connectedDevices = devices
            if let usb = devices.first(where: { $0.isReady && !$0.isWireless }) {
                usbSerial = usb.serial
                break
            }
            if !warnedUnauthorized, devices.contains(where: { !$0.isWireless && $0.state == "unauthorized" }) {
                warnedUnauthorized = true
                appendLog(.warning, "Phone is plugged in but unauthorized: accept \"Allow USB debugging\" on the phone.")
                showFeedback("Accept USB debugging on the phone")
            }
            try? await Task.sleep(for: .seconds(1))
        }

        guard let usbSerial, !Task.isCancelled else {
            if !Task.isCancelled {
                let msg = "No USB phone detected. Plug it in and press Connect again."
                appendLog(.error, msg)
                status = .error(msg)
            }
            return nil
        }

        // Work out the phone's address *before* adbd restarts in TCP mode.
        let phoneIPs = await adbService.phoneIPv4Addresses(adbBinary: adbBinary, serial: usbSerial)
        let gateway = await adbService.detectHotspotGatewayIP()
        if let gateway { detectedGatewayIP = gateway }
        let chosenIP: String? = {
            // Mac on phone's hotspot: the Mac's router IS the phone.
            if let gateway, phoneIPs.contains(where: { $0.ip == gateway }) { return gateway }
            // Shared Wi-Fi: use the phone's Wi-Fi client address.
            if let wifi = phoneIPs.first(where: { $0.iface.hasPrefix("wlan") }) { return wifi.ip }
            if let hotspot = phoneIPs.first(where: { $0.iface.hasPrefix("swlan") || $0.iface.hasPrefix("ap") }) { return hotspot.ip }
            return gateway
        }()
        appendLog(.info, "Phone addresses: \(phoneIPs.map { "\($0.iface)=\($0.ip)" }.joined(separator: ", "))")

        guard let ip = chosenIP else {
            let msg = "Could not determine the phone's IP. Is the Mac on the phone's hotspot?"
            appendLog(.error, msg)
            status = .error(msg)
            return nil
        }

        appendLog(.info, "Running adb -s \(usbSerial) tcpip \(port)...")
        let tcpipRes = try? await adbService.enableTCPIP(adbBinary: adbBinary, serial: usbSerial, port: port)
        let tcpipOut = tcpipRes?.output.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let tcpipRes, tcpipRes.exitCode == 0 else {
            let msg = "adb tcpip failed: \(tcpipOut.isEmpty ? "unknown error" : tcpipOut)"
            appendLog(.error, msg)
            status = .error(msg)
            return nil
        }
        appendLog(.success, tcpipOut.isEmpty ? "Wireless ADB enabled on port \(port)." : tcpipOut)

        let wirelessSerial = "\(ip):\(port)"
        for _ in 0..<8 where !Task.isCancelled {
            status = .waitingForPhone(attempt: 1, targetIP: ip)
            try? await Task.sleep(for: .seconds(1.5))
            let res = try? await adbService.connect(adbBinary: adbBinary, ip: ip, port: port)
            let out = res?.output.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !out.isEmpty { appendLog(.info, out) }
            let devices = (try? await adbService.listDevices(adbBinary: adbBinary)) ?? []
            connectedDevices = devices
            if devices.contains(where: { $0.serial == wirelessSerial && $0.isReady }) {
                // Save the working address so next time we go straight to it.
                config.lastConnectedHotspotIP = ip
                if !config.manualIP.trimmingCharacters(in: .whitespaces).isEmpty, config.manualIP != ip {
                    appendLog(.info, "Updating saved manual IP \(config.manualIP) → \(ip)")
                    config.manualIP = ip
                }
                dismissedUSBPromptGateway = nil
                appendLog(.success, "Wireless ADB restored at \(wirelessSerial). You can unplug USB.")
                showFeedback("Wireless restored, you can unplug USB")
                return wirelessSerial
            }
        }

        if !Task.isCancelled {
            let msg = "Enabled TCP mode but couldn't connect to \(wirelessSerial)."
            appendLog(.error, msg)
            status = .error(msg)
        }
        return nil
    }

    private func onWirelessConnected(ip: String, adbBinary: String, serial: String) {
        appendLog(.success, "Connected to \(serial)")
        dismissedUSBPromptGateway = nil
        config.lastConnectedHotspotIP = ip
        startTelemetryPolling(adbBinary: adbBinary, serial: serial)
        startNotificationPolling(adbBinary: adbBinary, serial: serial)
        Task {
            if config.displayMode == .virtualDesktop {
                await adbService.ensureFreeformDesktopSettings(adbBinary: adbBinary, serial: serial)
            }
            await adbService.setAndroidPointerTuning(
                adbBinary: adbBinary,
                serial: serial,
                speed: config.androidPointerSpeed,
                scrollSpeed: config.androidScrollSpeed
            )
            discoveredApps = await adbService.listInstalledUserApps(adbBinary: adbBinary, serial: serial)
        }
    }

    private func startScrcpy(
        scrcpyBinary: String,
        serial: String,
        startAppPackage: String? = nil
    ) {
        let sessionID = UUID()
        mainSessionID = sessionID
        status = .launchingScrcpy(serial: serial)
        var recordURL: URL?
        if config.recordSession {
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            recordURL = downloads.appendingPathComponent("S22-DeX-\(formatter.string(from: Date())).mp4")
        }
        let placement = resolveMainWindowPlacement()
        let isWireless = serial.contains(":")
        let effectiveBitrate = (isWireless && config.autoBitrateGuard) ? min(config.bitrateMbps, 8) : config.bitrateMbps
        var args = config.buildScrcpyArguments(
            serial: serial,
            startAppPackage: startAppPackage,
            recordFileURL: recordURL,
            windowOrigin: placement.origin,
            fullscreen: placement.fullscreen,
            effectiveBitrateMbps: effectiveBitrate
        )
        if isMacAudioToPhoneActive {
            args.removeAll { $0.hasPrefix("--audio-source=") || $0 == "--audio-dup" || $0.hasPrefix("--audio-buffer=") }
            if !args.contains("--no-audio") {
                args.append("--no-audio")
            }
        }
        appendLog(.info, "Launching: \(scrcpyBinary) \(args.joined(separator: " "))")

        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpyBinary,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(.info, line)
                    }
                },
                onExit: { [weak self] code in
                    Task { @MainActor [weak self] in
                        guard let self, self.mainSessionID == sessionID else { return }
                        self.scrcpyProcess = nil
                        self.mainSessionID = nil
                        self.telemetryTask?.cancel()
                        self.telemetryTask = nil
                        self.notificationTask?.cancel()
                        self.notificationTask = nil
                        self.sidebarSyncTask?.cancel()
                        self.sidebarSyncTask = nil
                        self.sidebarController.close()
                        self.scrollZoomService.stop()
                        self.autoFitWatcher.stop()
                        self.isAccessibilityMissingForZoom = false

                        if self.userInitiatedStop || code == 0 || code == 15 {
                            self.appendLog(.info, "scrcpy exited cleanly (code \(code)).")
                            self.status = .idle
                            if let adb = self.resolvedAdbPath {
                                Task {
                                    await self.adbService.refreshPhoneDisplayUI(adbBinary: adb, serial: serial)
                                }
                            }
                        } else if self.config.autoReconnect {
                            self.appendLog(.warning, "Connection dropped (code \(code)). Auto-reconnecting...")
                            self.status = .idle
                            try? await Task.sleep(for: .seconds(2))
                            if !self.userInitiatedStop {
                                self.connectAndLaunch(startAppPackage: startAppPackage)
                            }
                        } else {
                            let msg = "scrcpy exited with code \(code)."
                            self.appendLog(.error, msg)
                            self.status = .error(msg)
                        }
                    }
                }
            )
            scrcpyProcess = proc
            status = .running(serial: serial)
            bringScrcpyToFront(pid: proc.pid)
            startSidebarSync(forPID: proc.pid)
            cachedDexDisplayID = nil
            // Use verified ADB keycombination 113 70/69 (proven on One UI 8 Samsung Notes;
            // SDL3 ignores synthetic CGEvent.postToPid).
            scrollZoomService.onZoom = { [weak self] zoomIn in
                Task { @MainActor [weak self] in
                    self?.zoomDex(zoomIn: zoomIn)
                }
            }
            let scrollStarted = scrollZoomService.start(forPID: proc.pid)
            isAccessibilityMissingForZoom = !scrollStarted
            if !scrollStarted {
                appendLog(.warning, "Ctrl+Scroll zoom needs Accessibility permission (use the sidebar 🔍+/🔍- buttons anytime).")
            }
            if config.autoFitDexWindows, let adb = resolvedAdbPath {
                autoFitWatcher.onAppDisplayed = { [weak self] pkg in
                    Task { @MainActor [weak self] in
                        guard let self, self.config.autoFitDexWindows,
                              let adbBin = self.resolvedAdbPath,
                              let ser = self.activeSerial else { return }
                        try? await Task.sleep(for: .milliseconds(250))
                        let fitted = await self.adbService.fitDexTaskIfOverflowing(adbBinary: adbBin, serial: ser)
                        if fitted {
                            self.appendLog(.info, "Auto-fitted oversized DeX window (\(pkg))")
                        }
                    }
                }
                autoFitWatcher.start(adbBinary: adb, serial: serial)
            }
            if useDeskModePlacement, startAppPackage == nil {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard let self,
                          case .running = self.status,
                          self.useDeskModePlacement,
                          self.appProcesses["__mini_sidecar__"]?.isRunning != true else { return }
                    self.launchMiniSidecar(app: nil)
                    self.showFeedback("Desk Mode active")
                }
            }
        } catch {
            appendLog(.error, error.localizedDescription)
            status = .error(error.localizedDescription)
        }
    }

    private func resolveMainWindowPlacement() -> (origin: (x: Int, y: Int)?, fullscreen: Bool) {
        if useDeskModePlacement,
           let primary = NSScreen.screens.first,
           let external = NSScreen.screens.first(where: { $0 != primary }) {
            let sdlX = Int(external.frame.origin.x) + 40
            let sdlY = Int(primary.frame.height - (external.frame.origin.y + external.frame.height)) + 40
            return ((sdlX, sdlY), true)
        }
        guard config.targetDisplayName != "Auto",
              let primary = NSScreen.screens.first,
              let target = NSScreen.screens.first(where: { $0.localizedName == config.targetDisplayName }) else {
            return (nil, false)
        }
        let isExternal = (target != primary)
        let sdlX = Int(target.frame.origin.x) + (isExternal ? 40 : 0)
        let sdlY = Int(primary.frame.height - (target.frame.origin.y + target.frame.height)) + (isExternal ? 40 : 0)
        return ((sdlX, sdlY), isExternal && config.fullscreenOnExternalDisplay)
    }

    private func miniSidecarCornerOrigin() -> (x: Int, y: Int)? {
        guard let primary = NSScreen.screens.first else { return nil }
        let visible = primary.visibleFrame
        let sdlX = Int(visible.maxX - 360)
        let sdlY = Int(primary.frame.height - visible.minY - 620)
        return (max(0, sdlX), max(28, sdlY))
    }

    private func startSidebarSync(forPID pid: Int32) {
        sidebarSyncTask?.cancel()
        guard config.showDockedSidebar else {
            sidebarController.close()
            return
        }
        sidebarController.attach(to: self)
        sidebarSyncTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if !self.config.showDockedSidebar {
                    self.sidebarController.hide()
                } else {
                    let frame = await Task.detached(priority: .utility) {
                        WindowTrackerService.mainWindowFrame(forPID: pid)
                    }.value
                    self.sidebarController.update(
                        dexWindow: frame,
                        dexPID: pid,
                        hiddenByPrivacy: self.isPrivacyShieldOn
                    )
                }
                try? await Task.sleep(for: .milliseconds(1000))
            }
        }
    }

    private func bringScrcpyToFront(pid: Int32) {
        Task { @MainActor in
            for delay in [0.6, 0.8, 1.0] {
                try? await Task.sleep(for: .seconds(delay))
                if let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated {
                    app.activate(options: [.activateAllWindows])
                    if app.isActive { break }
                }
            }
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func retryScrollZoomPermission() {
        guard let pid = scrcpyProcess?.pid, scrcpyProcess?.isRunning == true else {
            isAccessibilityMissingForZoom = false
            return
        }
        let ok = scrollZoomService.start(forPID: pid)
        isAccessibilityMissingForZoom = !ok
        showFeedback(ok ? "Ctrl+Scroll zoom enabled!" : "Still waiting for Accessibility permission")
    }

    func refreshPairingQR() {
        if let uri = companionServer.buildPairingURI(tunnelURL: remoteTunnelURL) {
            pairingURI = uri
            pairingQRImage = QRCodeHelper.generateQRImage(from: uri, size: 170)
        } else {
            pairingURI = nil
            pairingQRImage = nil
        }
    }

    func toggleRemoteTunnel() {
        if isRemoteTunnelActive {
            config.autoStartRemoteTunnel = false
            remoteTunnelService.stop()
            isRemoteTunnelActive = false
            remoteTunnelURL = nil
            refreshPairingQR()
            appendLog(.info, "Remote cloudflared tunnel stopped.")
            showFeedback("Remote tunnel stopped")
            return
        }
        config.autoStartRemoteTunnel = true
        startRemoteTunnel()
    }

    private func startRemoteTunnel() {
        let started = remoteTunnelService.start(
            onURL: { [weak self] wss in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.remoteTunnelURL = wss
                    self.isRemoteTunnelActive = true
                    self.refreshPairingQR()
                    self.appendLog(.success, "Remote tunnel ready: \(wss)")
                    self.showFeedback("Cloudflare link ready — scan QR")
                }
            },
            onStopped: { [weak self] message in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isRemoteTunnelActive = false
                    self.remoteTunnelURL = nil
                    self.refreshPairingQR()
                    self.appendLog(.warning, message)
                    self.showFeedback(message)
                }
            }
        )
        if started {
            isRemoteTunnelActive = true
            appendLog(.info, "Starting cloudflared remote link...")
            showFeedback("Starting Cloudflare link...")
        }
    }

    func copyPairingURIToClipboard() {
        guard let uri = pairingURI else {
            showFeedback("No pairing URI ready")
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(uri, forType: .string)
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        lastSyncedClipboardText = uri
        showFeedback("Copied Pairing URI to clipboard")
    }

    func copyRemoteTunnelURL() {
        guard let wss = remoteTunnelURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(wss, forType: .string)
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        lastSyncedClipboardText = wss
        showFeedback("Copied Cloudflare WSS URL")
    }

    func setDropFolderSync(_ enabled: Bool) {
        config.dropFolderSync = enabled
        if enabled {
            startDropFolderWatcher()
            NSWorkspace.shared.open(DropFolderWatcher.folderURL)
            showFeedback("Watching ~/GalaxDeck Drop")
        } else {
            dropFolderWatcher.stop()
            showFeedback("Drop folder watcher stopped")
        }
    }

    private func startDropFolderWatcher() {
        dropFolderWatcher.onNewFile = { [weak self] url in
            Task { @MainActor [weak self] in
                guard let self, self.companionDeviceName != nil else { return }
                await self.sendFilesViaCompanion([url])
                self.appendLog(.info, "Drop Folder → sent \(url.lastPathComponent)")
            }
        }
        dropFolderWatcher.start()
    }

    func handoffBrowserTabToPhone() {
        Task {
            guard let url = await BrowserHandoffService.activeBrowserURL() else {
                self.showFeedback("No active browser tab found")
                return
            }
            if let adb = self.resolvedAdbPath, let serial = self.activeSerial {
                _ = try? await self.adbService.openURL(adbBinary: adb, serial: serial, url: url)
                self.showFeedback("Sent browser tab to phone")
                self.appendLog(.success, "Handoff tab → \(url)")
            } else if self.companionDeviceName != nil {
                self.companionServer.sendSharePayload(kind: "url", content: url)
                self.showFeedback("Sent active tab URL to phone")
            } else {
                self.showFeedback("Connect or pair phone first")
            }
        }
    }

    func launchStudioWebcam() {
        if let proc = webcamProcess, proc.isRunning {
            proc.terminate()
            webcamProcess = nil
            showFeedback("Studio Webcam closed")
            return
        }
        guard let scrcpy = resolvedScrcpyPath, let serial = activeSerial else {
            showFeedback("Connect phone (USB or Wi-Fi ADB) first")
            return
        }
        let args = config.buildStudioWebcamArguments(serial: serial)
        do {
            let proc = try scrcpyService.launch(
                scrcpyBinary: scrcpy,
                arguments: args,
                adbBinary: resolvedAdbPath,
                onLine: { _ in },
                onExit: { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.webcamProcess = nil
                    }
                }
            )
            webcamProcess = proc
            appendLog(.success, "Launched 1080p/60 Studio Webcam (\(config.cameraFacing.label))")
            showFeedback("Studio Webcam active")
        } catch {
            appendLog(.error, "Webcam launch failed: \(error.localizedDescription)")
            showFeedback("Webcam launch failed")
        }
    }

    func regeneratePairingQR() {
        _ = companionServer.regenerateToken()
        companionDeviceName = nil
        refreshPairingQR()
        showFeedback("Generated new QR pairing token")
    }

    private func startCompanionServer() {
        notificationDelegate.onAction = { [weak self] key, action, replyText in
            self?.companionServer.sendNotificationAction(key: key, action: action, replyText: replyText)
        }
        notificationDelegate.configure()

        companionServer.onEvent = { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleCompanionEvent(event)
            }
        }
        companionServer.start()

        let dropServer = BinaryDropServer { [companionServer] in
            companionServer.pairingToken
        }
        dropServer.onFileReceived = { [weak self] url in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let item = ReceivedPhoneFile(
                    name: url.lastPathComponent,
                    url: url,
                    isAPK: url.pathExtension.lowercased() == "apk",
                    timestamp: Date()
                )
                self.receivedFromPhone = Array(([item] + self.receivedFromPhone).prefix(10))
                self.appendLog(.success, "Received from Samsung Galaxy → ~/Downloads/\(url.lastPathComponent)")
                self.showFeedback("Received \(url.lastPathComponent)")
                if let img = NSImage(contentsOf: url) {
                    if self.config.imageClipboardSync {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([img])
                        self.lastClipboardChangeCount = NSPasteboard.general.changeCount
                        self.appendLog(.info, "Copied received image to Mac clipboard")
                    }
                    self.screenshotOverlay.show(image: img, fileURL: url)
                } else {
                    await self.notificationBridge.postMacNotification(
                        title: "Received from Samsung Galaxy",
                        body: url.lastPathComponent,
                        identifier: "binary-drop-\(UUID().uuidString)"
                    )
                }
            }
        }
        dropServer.onError = { [weak self] err in
            Task { @MainActor [weak self] in
                self?.appendLog(.warning, err)
            }
        }
        dropServer.onOfferCompleted = { [weak self] offerId, success in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let name = self.pendingCompanionOffers.removeValue(forKey: offerId) ?? "file"
                if success {
                    self.appendLog(.success, "Phone received \(name) (Download/GalaxDeck)")
                    self.showFeedback("Sent \(name) to phone")
                } else {
                    self.appendLog(.error, "Transfer of \(name) to phone failed")
                    self.showFeedback("Transfer of \(name) failed")
                }
            }
        }
        dropServer.start()
        binaryDropServer = dropServer

        if config.enableMCPServer {
            startMCPServer()
        }
        if config.enableWebDAVMount {
            startWebDAVServer()
        }

        refreshPairingQR()
    }

    private func startMCPServer() {
        let server = MCPServerService()
        server.onToolCall = { [weak self] name, args in
            guard let self else { return "Unavailable" }
            return await self.handleMCPTool(name: name, args: args)
        }
        server.start()
        mcpServer = server
    }

    private func startWebDAVServer() {
        let server = WebDAVServerService { [weak self] in
            await MainActor.run {
                (self?.resolvedAdbPath, self?.activeSerial)
            }
        }
        server.start()
        webdavServer = server
    }

    @MainActor
    private func handleMCPTool(name: String, args: [String: String]) async -> String {
        switch name {
        case "get_phone_status":
            let bat = telemetry.map { "\($0.batteryLevel)%" } ?? "unknown"
            let temp = telemetry?.temperatureC.map { String(format: "%.1f°C", $0) } ?? "unknown"
            let lat = latencyMs.map { "\($0)ms" } ?? "unknown"
            return "status=\(statusTitle), serial=\(activeSerial ?? "none"), battery=\(bat), temp=\(temp), latency=\(lat)"
        case "snap_dex_screenshot":
            await captureInstantScreenshot()
            return "Captured DeX screenshot to ~/Downloads and clipboard."
        case "send_file_to_phone":
            if let path = args["local_path"] {
                await sendFiles([URL(fileURLWithPath: path)])
                return "Sent \(path) to Samsung Galaxy."
            }
            return "Missing local_path"
        case "open_url_on_phone":
            if let url = args["url"], let adb = resolvedAdbPath, let serial = activeSerial {
                _ = try? await adbService.openURL(adbBinary: adb, serial: serial, url: url)
                return "Opened \(url) on Samsung Galaxy."
            }
            return "Phone not connected or missing url"
        case "toggle_privacy_shield":
            togglePrivacyShield()
            return "Privacy Shield is now \(isPrivacyShieldOn ? "ON" : "OFF")"
        default:
            return "Unknown tool: \(name)"
        }
    }

    private func handleCompanionEvent(_ event: CompanionIncomingEvent) {
        switch event {
        case .connected(let deviceName, let model, let transport):
            companionDeviceName = "\(model) (\(deviceName))"
            companionTransport = transport
            appendLog(.success, "Companion connected via \(transport.rawValue): \(model)")
            showFeedback("Phone linked via \(transport.rawValue)")
            startCompanionTelemetryLoop()
            if isMacAudioToPhoneActive {
                companionServer.sendMacAudioStream(enabled: true, port: AudioProto.port)
            }
        case .disconnected:
            companionDeviceName = nil
            companionTransport = nil
            companionTelemetryTask?.cancel()
            companionTelemetryTask = nil
            appendLog(.info, "Phone Companion disconnected")
        case .rejected(let reason):
            appendLog(.warning, "Companion rejected: \(reason)")
        case .telemetry(let battery, let charging, let tempC):
            telemetry = PhoneTelemetry(batteryLevel: battery, isCharging: charging, temperatureC: tempC)
        case .notification(let appName, let title, let text, let otpCode, let key):
            if let otpCode, config.autoCopyOTP {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(otpCode, forType: .string)
                lastClipboardChangeCount = NSPasteboard.general.changeCount
                showFeedback("Copied 2FA code \(otpCode) from \(appName)")
            }
            if config.mirrorNotifications, !isPrivacyShieldOn {
                Task {
                    await notificationBridge.postMacNotification(
                        title: title.isEmpty ? appName : "\(appName): \(title)",
                        body: text,
                        identifier: "companion-\(key)",
                        categoryIdentifier: "DEXBRIDGE_MESSAGE",
                        userInfo: ["notifKey": key]
                    )
                }
            }
        case .sharePayload(let kind, let content, _):
            if kind == "URL", let url = URL(string: content) {
                NSWorkspace.shared.open(url)
                appendLog(.info, "Opened link from phone: \(content)")
                showFeedback("Opened link from phone")
            } else {
                let clean = content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { break }
                lastSyncedClipboardText = clean
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(clean, forType: .string)
                lastClipboardChangeCount = NSPasteboard.general.changeCount
                clipboardHistory.removeAll { $0 == clean }
                clipboardHistory.insert(clean, at: 0)
                if clipboardHistory.count > 12 {
                    clipboardHistory.removeLast(clipboardHistory.count - 12)
                }
                lastClipPreview = String(clean.prefix(40))
                lastClipDirection = "Phone → Mac"
                lastClipTime = Date()
                appendLog(.success, "Clipboard from Phone → Mac (\(clean.count) chars)")
                showFeedback("Clip from Phone: \(String(clean.prefix(28)))")
                if scrcpyProcess?.isRunning != true, !isPrivacyShieldOn {
                    Task {
                        await notificationBridge.postMacNotification(
                            title: "Clipboard from Phone",
                            body: String(clean.prefix(120)),
                            identifier: "clip-phone-\(UUID().uuidString)"
                        )
                    }
                }
            }
        case .macCommand(let command, let argument):
            switch command {
            case "SNAP_DEX":
                Task { await captureInstantScreenshot() }
            case "TOGGLE_PRIVACY_SHIELD":
                togglePrivacyShield()
            case "SET_AUDIO_MAC":
                setAudioRoute(.mac)
            case "SET_AUDIO_PHONE":
                setAudioRoute(.phone)
            case "SET_AUDIO_BOTH":
                setAudioRoute(.both)
            case "TOGGLE_PHONE_MIC":
                togglePhoneMic()
            case "TOGGLE_VOICE_MEMO":
                toggleVoiceMemo()
            case "MEDIA_PLAY_PAUSE":
                Task { await sendMediaKey("KEYCODE_MEDIA_PLAY_PAUSE") }
            case "FOCUS_DEX":
                if let proc = scrcpyProcess, proc.isRunning {
                    bringScrcpyToFront(pid: proc.pid)
                } else if !status.isBusy {
                    connectAndLaunch()
                }
            case "WINDOW_SNAP_LEFT", "WINDOW_SNAP_RIGHT", "WINDOW_MAXIMIZE", "WINDOW_CENTER",
                 "SPACE_LEFT", "SPACE_RIGHT", "MISSION_CONTROL":
                TrackpadInjectorService.handleWindowOrSpace(command: command)
            case "RUN_MACRO_SCRIPT":
                if let script = argument, !script.isEmpty {
                    Task {
                        let res = try? await ProcessRunner.run(executable: "/bin/zsh", arguments: ["-lc", script])
                        let code = res?.exitCode ?? -1
                        self.appendLog(code == 0 ? .success : .warning, "Macro script exited (\(code))")
                        self.showFeedback(code == 0 ? "Macro executed" : "Macro failed (\(code))")
                    }
                }
            case "LAUNCH_MAC_APP":
                if let appName = argument, !appName.isEmpty {
                    Task {
                        let res = try? await ProcessRunner.run(executable: "/usr/bin/open", arguments: ["-a", appName])
                        if res?.exitCode == 0 {
                            self.showFeedback("Launched \(appName)")
                        } else {
                            self.appendLog(.warning, "Could not launch \(appName)")
                        }
                    }
                }
            case "OPEN_MAC_URL":
                if let raw = argument, let url = URL(string: raw) {
                    NSWorkspace.shared.open(url)
                    showFeedback("Opened URL on Mac")
                }
            case "LOCK_MAC":
                Task {
                    _ = try? await ProcessRunner.run(executable: "/usr/bin/pmset", arguments: ["displaysleepnow"])
                    self.showFeedback("Mac display locked")
                }
            case "ANDROID_SNAP_LEFT":
                snapAndroidWindow(.left)
            case "ANDROID_SNAP_RIGHT":
                snapAndroidWindow(.right)
            case "ANDROID_SNAP_FULL":
                snapAndroidWindow(.maximize)
            case "ANDROID_FORCE_RESIZABLE":
                forceTopAndroidWindowResizable()
            case "ANDROID_PULL_PHONE_APP":
                pullPhoneAppToDex()
            default:
                break
            }
        case .nowPlaying(let title, let artist, let source, let isPlaying):
            nowPlaying = isPlaying ? NowPlayingInfo(title: title, artist: artist, source: source, isPlaying: true) : nil
        }
    }

    private func startCompanionTelemetryLoop() {
        companionTelemetryTask?.cancel()
        companionTelemetryTask = Task { [weak self] in
            // Prime CPU tick baseline
            _ = SystemMonitorService.readMacTelemetry()
            try? await Task.sleep(for: .milliseconds(500))
            while !Task.isCancelled {
                guard let self, self.companionDeviceName != nil else { return }
                let snap = SystemMonitorService.readMacTelemetry()
                self.companionServer.sendMacTelemetry(snap)
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func startTelemetryPolling(adbBinary: String, serial: String) {
        telemetryTask?.cancel()
        sessionStartBytes = SystemMonitorService.readWiFiBytes()
        didTriggerThermalGuard = false
        highLatencyStreak = 0

        telemetryTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let hasCompanion = self.companionDeviceName != nil
                let checkCalls = self.config.autoPauseMacMedia
                let checkPing = self.config.autoBitrateGuard

                async let infoTask: PhoneTelemetry? = hasCompanion
                    ? self.telemetry
                    : self.adbService.fetchBatteryTelemetry(adbBinary: adbBinary, serial: serial)
                async let pingTask: Int? = checkPing
                    ? self.adbService.measureLatencyMs(ip: self.effectiveTargetIP)
                    : nil
                async let callTask: Bool = checkCalls
                    ? self.adbService.isPhoneCallOrMediaActive(adbBinary: adbBinary, serial: serial)
                    : false

                let info = await infoTask
                let ping = await pingTask
                let callActive = await callTask

                if self.telemetry != info { self.telemetry = info }
                if self.latencyMs != ping { self.latencyMs = ping }

                // Update session data counter
                if let start = self.sessionStartBytes,
                   let now = SystemMonitorService.readWiFiBytes(),
                   now.rxBytes >= start.rxBytes,
                   now.txBytes >= start.txBytes {
                    let rx = ByteCountFormatter.string(fromByteCount: Int64(now.rxBytes - start.rxBytes), countStyle: .file)
                    let tx = ByteCountFormatter.string(fromByteCount: Int64(now.txBytes - start.txBytes), countStyle: .file)
                    let nextText = "↓ \(rx) · ↑ \(tx)"
                    if self.sessionDataText != nextText {
                        self.sessionDataText = nextText
                    }
                }

                // Smart Rule: Auto-Pause Mac Media on incoming/active phone call
                if checkCalls && callActive && !self.wasPhoneCallActive {
                    await SystemMonitorService.pauseMacMediaIfPlaying()
                    self.appendLog(.info, "Phone call detected — paused Mac media.")
                }
                self.wasPhoneCallActive = callActive

                // Thermal & Battery Guard (warn only — never overwrite user's FPS/bitrate settings)
                if self.config.autoThermalGuard, !self.didTriggerThermalGuard, let info {
                    let isHot = (info.temperatureC ?? 0) >= 42.0
                    let isLowBattery = info.batteryLevel <= 20 && !info.isCharging
                    if isHot || isLowBattery {
                        self.didTriggerThermalGuard = true
                        let reason = isHot ? "Phone warm (\(String(format: "%.1f°C", info.temperatureC ?? 42)))" : "Battery low (\(info.batteryLevel)%)"
                        self.appendLog(.warning, "\(reason) — consider lowering bitrate or plugging in.")
                        self.showFeedback("\(reason)")
                    }
                }

                // Adaptive Hotspot Bitrate Guard (warn only — never overwrite saved bitrate)
                if checkPing, let ping {
                    if ping > 80 {
                        self.highLatencyStreak += 1
                        if self.highLatencyStreak >= 3 {
                            self.highLatencyStreak = 0
                            self.appendLog(.warning, "High hotspot latency (\(ping)ms).")
                            self.showFeedback("Hotspot slow (\(ping)ms)")
                        }
                    } else {
                        self.highLatencyStreak = 0
                    }
                }

                // Mac -> Phone Now Playing sync
                if hasCompanion, let macTrack = await SystemMonitorService.readMacNowPlaying() {
                    if self.nowPlaying != macTrack {
                        self.nowPlaying = macTrack
                        self.companionServer.sendNowPlaying(
                            title: macTrack.title,
                            artist: macTrack.artist,
                            source: macTrack.source,
                            isPlaying: macTrack.isPlaying
                        )
                    }
                }

                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private func startNotificationPolling(adbBinary: String, serial: String) {
        // Disabled periodic `adb shell dumpsys notification --noredact` polling:
        // dumping NotificationManagerService over Wi-Fi ADB stalls Android's system_server
        // and starves scrcpy's video stream. Use the zero-overhead Android Companion WebSocket
        // for real-time notification mirroring and 2FA OTP autofill instead.
        notificationTask?.cancel()
        notificationTask = nil
    }

    private func startClipboardMonitor() {
        clipboardTask?.cancel()
        clipboardTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self,
                      self.activeSerial != nil || self.companionDeviceName != nil else { continue }
                let count = NSPasteboard.general.changeCount
                if count != self.lastClipboardChangeCount {
                    self.lastClipboardChangeCount = count
                    if self.config.imageClipboardSync,
                       self.companionDeviceName != nil,
                       let pngData = Self.readPasteboardPNG() {
                        let tmp = FileManager.default.temporaryDirectory
                            .appendingPathComponent("GalaxDeck-Clip-\(Int(Date().timeIntervalSince1970)).png")
                        if (try? pngData.write(to: tmp)) != nil {
                            Task {
                                await self.sendFilesViaCompanion([tmp])
                                self.appendLog(.info, "Image Clipboard → pushed PNG to phone")
                            }
                        }
                    } else if let text = NSPasteboard.general.string(forType: .string)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !text.isEmpty {
                        self.clipboardHistory.removeAll { $0 == text }
                        self.clipboardHistory.insert(text, at: 0)
                        if self.clipboardHistory.count > 12 {
                            self.clipboardHistory.removeLast(self.clipboardHistory.count - 12)
                        }
                        if self.config.autoClipboardSync,
                           self.companionDeviceName != nil,
                           text != self.lastSyncedClipboardText {
                            self.lastSyncedClipboardText = text
                            self.companionServer.sendSharePayload(kind: "CLIPBOARD", content: text)
                            self.lastClipPreview = String(text.prefix(40))
                            self.lastClipDirection = "Mac → Phone"
                            self.lastClipTime = Date()
                            self.appendLog(.info, "Clipboard Mac → Phone (\(text.count) chars)")
                        }
                    }
                }
            }
        }
    }

    private static func readPasteboardPNG() -> Data? {
        let pb = NSPasteboard.general
        if let png = pb.data(forType: .png), !png.isEmpty { return png }
        if let tiff = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff) {
            return rep.representation(using: .png, properties: [:])
        }
        return nil
    }

    private func registerHotKeys() {
        hotKeyService.registerDefaultHotKeys(
            onToggleDeX: { [weak self] in
                guard let self else { return }
                if let proc = self.scrcpyProcess, proc.isRunning {
                    self.bringScrcpyToFront(pid: proc.pid)
                } else if !self.status.isBusy {
                    self.connectAndLaunch()
                }
            },
            onSnapScreenshot: { [weak self] in
                guard let self else { return }
                Task { await self.captureInstantScreenshot() }
            },
            onTogglePrivacyShield: { [weak self] in
                guard let self else { return }
                self.togglePrivacyShield()
            },
            onLockAndVanish: { [weak self] in
                guard let self else { return }
                self.lockAndVanish()
            }
        )
    }

    private func startHotspotMonitorIfNeeded() {
        hotspotMonitorTask?.cancel()
        hotspotMonitorTask = nil
        guard config.autoConnectOnHotspot else { return }

        hotspotMonitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self, !self.status.isBusy else { continue }
                let target = self.config.lastConnectedHotspotIP
                guard !target.isEmpty,
                      let gw = await self.adbService.detectHotspotGatewayIP() else { continue }
                // User already dismissed the "plug USB" dialog on this network: don't nag.
                if gw == self.dismissedUSBPromptGateway { continue }
                if gw == target {
                    self.detectedGatewayIP = gw
                    self.appendLog(.info, "Detected known hotspot (\(gw)). Auto-connecting...")
                    self.connectAndLaunch()
                } else if gw != self.lastProbedGateway {
                    // Hotspot subnet changed (Android randomizes it): probe once per new gateway.
                    self.lastProbedGateway = gw
                    if await self.adbService.isPortOpen(ip: gw, port: self.config.port) {
                        self.detectedGatewayIP = gw
                        self.appendLog(.info, "New gateway \(gw) accepts ADB. Auto-connecting...")
                        self.connectAndLaunch()
                    }
                }
            }
        }
    }

    private func showFeedback(_ message: String) {
        actionFeedback = message
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.actionFeedback = nil
        }
    }

    private func appendLog(_ level: LogEntry.Level, _ message: String) {
        logs.append(LogEntry(timestamp: Date(), level: level, message: message))
        if logs.count > 250 {
            logs.removeFirst(logs.count - 250)
        }
    }

    private func saveConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.configDefaultsKey)
        }
    }
}

private final class NotificationActionDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    var onAction: (@Sendable (String, String, String?) -> Void)?

    func configure() {
        let reply = UNTextInputNotificationAction(
            identifier: "REPLY_ACTION",
            title: "Reply",
            options: [],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Reply on Samsung Galaxy..."
        )
        let dismiss = UNNotificationAction(
            identifier: "DISMISS_ACTION",
            title: "Dismiss",
            options: [.destructive]
        )
        let category = UNNotificationCategory(
            identifier: "DEXBRIDGE_MESSAGE",
            actions: [reply, dismiss],
            intentIdentifiers: [],
            options: []
        )
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([category])
        center.delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let key = response.notification.request.content.userInfo["notifKey"] as? String
        if let key {
            if let textResp = response as? UNTextInputNotificationResponse,
               response.actionIdentifier == "REPLY_ACTION" {
                onAction?(key, "REPLY", textResp.userText)
            } else if response.actionIdentifier == "DISMISS_ACTION" {
                onAction?(key, "DISMISS", nil)
            }
        }
        completionHandler()
    }
}
