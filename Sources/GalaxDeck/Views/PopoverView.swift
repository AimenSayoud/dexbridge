import SwiftUI
import UniformTypeIdentifiers

private enum PopoverTab: String, CaseIterable, Identifiable {
    case cockpit = "Cockpit"
    case display = "Display"
    case audio = "Audio"
    case system = "System"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cockpit: return "square.grid.2x2"
        case .display: return "display"
        case .audio: return "waveform"
        case .system: return "cpu"
        }
    }
}

struct PopoverView: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var viewModel: BridgeViewModel
    @State private var selectedTab: PopoverTab = .cockpit
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 10) {
            headerSection
            statusCard

            if let feedback = viewModel.actionFeedback {
                HStack(spacing: 6) {
                    Circle().fill(DexTheme.cyan).frame(width: 5, height: 5)
                    Text(feedback)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(DexTheme.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DexTheme.cyan.opacity(0.35), lineWidth: 1))
                .transition(.opacity)
            }

            tabBar

            Group {
                switch selectedTab {
                case .cockpit:
                    cockpitTab
                case .display:
                    displayTab
                case .audio:
                    AudioConsoleView(viewModel: viewModel)
                case .system:
                    systemTab
                }
            }

            bottomStatusBar
        }
        .padding(14)
        .frame(width: 404)
        .background(DexTheme.canvas)
        .preferredColorScheme(.dark)
        .animation(.snappy(duration: 0.18), value: selectedTab)
        .animation(.snappy(duration: 0.18), value: viewModel.actionFeedback)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileDrop(providers)
        }
        .task {
            await viewModel.refreshEnvironment()
        }
    }

    // MARK: - Header & Hero Status

    private var headerSection: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(DexTheme.primaryGradient)
                    .frame(width: 28, height: 28)
                Image(systemName: "desktopcomputer.and.macbook")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("GalaxDeck")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                Text("SAMSUNG GALAXY · CONTINUITY CONSOLE")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DexTheme.cyan.opacity(0.85))
            }

            Spacer()

            if let ms = viewModel.latencyMs {
                latencyBadge(ms)
            }

            if let telemetry = viewModel.telemetry {
                batteryBadge(telemetry)
            }

            Button {
                viewModel.togglePrivacyShield()
            } label: {
                Image(systemName: viewModel.isPrivacyShieldOn ? "eye.slash.fill" : "eye")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(viewModel.isPrivacyShieldOn ? DexTheme.amber : .white.opacity(0.7))
            }
            .buttonStyle(.borderless)
            .help("Privacy Shield (⌘⇧P)")

            Button {
                Task { await viewModel.refreshEnvironment() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.borderless)
            .help("Refresh network & ADB")

            Button {
                viewModel.shutdownForQuit()
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DexTheme.coral.opacity(0.9))
            }
            .buttonStyle(.borderless)
            .help("Quit GalaxDeck")
        }
    }

    private var statusCard: some View {
        DexCard(isHighlighted: isDropTargeted) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    statusDot
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.statusTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            if viewModel.status.isBusy, let device = viewModel.connectedDevices.first(where: { $0.isReady }) {
                                DexMetricPill(
                                    icon: device.isWireless ? "wifi" : "cable.connector",
                                    value: device.isWireless ? "DeX · Wi-Fi" : "DeX · USB",
                                    color: DexTheme.emerald
                                )
                            } else if let transport = viewModel.companionTransport, viewModel.companionDeviceName != nil {
                                DexMetricPill(
                                    icon: transport == .tunnel ? "globe" : "wifi",
                                    value: transport == .tunnel ? "Cloudflare" : "Wi-Fi Linked",
                                    color: transport == .tunnel ? DexTheme.cyan : DexTheme.emerald
                                )
                            } else {
                                DexMetricPill(icon: "wifi", value: viewModel.effectiveTargetIP)
                            }
                            if let device = viewModel.connectedDevices.first(where: { $0.isReady }) {
                                DexMetricPill(icon: "iphone", value: device.model ?? device.serial, color: DexTheme.emerald)
                            }
                            if let dataText = viewModel.sessionDataText {
                                DexMetricPill(icon: "arrow.up.arrow.down", value: dataText, color: .white.opacity(0.75))
                            }
                        }
                    }
                    Spacer()
                }

                if viewModel.status.isBusy {
                    Button {
                        viewModel.stopSession()
                    } label: {
                        Label(stopButtonTitle, systemImage: "stop.fill")
                    }
                    .buttonStyle(DexPrimaryButtonStyle(gradient: DexTheme.dangerGradient))
                } else {
                    HStack(spacing: 8) {
                        Button {
                            viewModel.connectAndLaunch()
                        } label: {
                            Label("Launch DeX", systemImage: "play.fill")
                        }
                        .buttonStyle(DexPrimaryButtonStyle())

                        Button {
                            viewModel.launchDeskMode()
                        } label: {
                            Label("Desk Mode", systemImage: "rectangle.on.rectangle.angled")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(DexTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .help("DeX fullscreen on external monitor + Mini Sidecar")
                    }
                }

                if viewModel.connectedDevices.contains(where: { $0.isReady && !$0.isWireless }) && !viewModel.status.isBusy {
                    HStack(spacing: 8) {
                        Button {
                            Task { await viewModel.enableWirelessViaUSB() }
                        } label: {
                            Label("Enable Wireless (USB)", systemImage: "bolt.horizontal.fill")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            viewModel.launchOverUSBIfConnected()
                        } label: {
                            Label("Launch USB", systemImage: "cable.connector")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(PopoverTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        isSelected ? DexTheme.cyan.opacity(0.20) : DexTheme.surface,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isSelected ? DexTheme.cyan.opacity(0.6) : DexTheme.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Tab 1: Cockpit

    private var cockpitTab: some View {
        VStack(spacing: 10) {
            if viewModel.isAccessibilityMissingForZoom {
                DexCard {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised.fill")
                            .foregroundStyle(DexTheme.amber)
                            .font(.caption)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Ctrl+Scroll Zoom needs Accessibility")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("Toggle GalaxDeck OFF/ON after rebuilds.")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer()
                        Button("Grant") {
                            viewModel.openAccessibilitySettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button("Retry") {
                            viewModel.retryScrollZoomPermission()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }

            DexCard {
                VStack(spacing: 8) {
                    DexSectionHeader(title: "Quick Actions", icon: "bolt.fill")

                    HStack(spacing: 8) {
                        DexTileButton(title: "Files", icon: "folder.fill", isDisabled: viewModel.activeSerial == nil) {
                            NSApp.activate(ignoringOtherApps: true)
                            openWindow(id: "phone-files")
                        }
                        DexTileButton(title: "Send / APK", icon: "square.and.arrow.up", isDisabled: viewModel.activeSerial == nil && viewModel.companionDeviceName == nil) {
                            viewModel.pickAndSendFiles()
                        }
                        DexTileButton(title: "Snap DeX", icon: "camera.viewfinder", isDisabled: viewModel.activeSerial == nil && !viewModel.status.isBusy) {
                            Task { await viewModel.captureInstantScreenshot() }
                        }
                    }

                    HStack(spacing: 8) {
                        DexTileButton(title: "Open URL", icon: "link", isDisabled: viewModel.activeSerial == nil) {
                            Task { await viewModel.openClipboardURLOnPhone() }
                        }

                        DexTileButton(title: "Finder", icon: "externaldrive.fill", isDisabled: viewModel.activeSerial == nil) {
                            viewModel.mountInFinder()
                        }

                        DexTileButton(title: "Tab", icon: "safari", isDisabled: viewModel.activeSerial == nil && viewModel.companionDeviceName == nil) {
                            viewModel.handoffBrowserTabToPhone()
                        }
                    }

                    HStack(spacing: 8) {
                        DexTileButton(title: "Webcam", icon: "video.fill", isDisabled: viewModel.activeSerial == nil) {
                            viewModel.launchStudioWebcam()
                        }

                        Menu {
                            ForEach(viewModel.config.pinnedApps) { app in
                                Button("Pop Out \(app.name)") {
                                    viewModel.launchPinnedApp(app)
                                }
                            }
                            Divider()
                            Button("Mini Sidecar Window") {
                                viewModel.launchMiniSidecar()
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: "macwindow.badge.plus")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                                Text("Pop Out")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(DexTheme.borderSubtle, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .disabled(viewModel.activeSerial == nil)
                        .opacity(viewModel.activeSerial == nil ? 0.45 : 1)
                        .frame(maxWidth: .infinity)

                        Menu {
                            Button("Push Mac Clipboard → Phone") {
                                viewModel.pushClipboardToPhone()
                            }
                            Divider()
                            if viewModel.clipboardHistory.isEmpty {
                                Text("No clipboard history yet")
                            } else {
                                ForEach(viewModel.clipboardHistory, id: \.self) { snippet in
                                    Button(String(snippet.prefix(48))) {
                                        viewModel.copyClipboardHistoryItem(snippet)
                                    }
                                }
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: "doc.on.clipboard.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                                Text("Clips")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(DexTheme.borderSubtle, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            DexCard {
                VStack(spacing: 9) {
                    DexSectionHeader(title: "Audio & Mic", icon: "waveform")

                    HStack(spacing: 6) {
                        ForEach(AudioRoute.allCases) { route in
                            let selected = viewModel.config.audioRoute == route
                            let icon = switch route {
                            case .mac: "laptopcomputer"
                            case .phone: "iphone"
                            case .both: "speaker.wave.2.fill"
                            }
                            Button {
                                viewModel.setAudioRoute(route)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: icon)
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(route.rawValue)
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundStyle(selected ? .white : .white.opacity(0.6))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    selected ? DexTheme.cyan.opacity(0.22) : DexTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(selected ? DexTheme.cyan : DexTheme.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            viewModel.togglePhoneMic()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: viewModel.isPhoneMicActive ? "mic.fill" : "mic")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(viewModel.isPhoneMicActive ? DexTheme.cyan : .white.opacity(0.65))
                                Text(viewModel.isPhoneMicActive ? "Live Mic" : "Phone Mic")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer()
                                Circle()
                                    .fill(viewModel.isPhoneMicActive ? DexTheme.emerald : Color.white.opacity(0.18))
                                    .frame(width: 7, height: 7)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                viewModel.isPhoneMicActive ? DexTheme.cyan.opacity(0.14) : DexTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(viewModel.isPhoneMicActive ? DexTheme.cyan.opacity(0.55) : DexTheme.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.activeSerial == nil && !viewModel.isPhoneMicActive)

                        Button {
                            viewModel.toggleVoiceMemo()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: viewModel.isRecordingVoiceMemo ? "stop.circle.fill" : "waveform.circle")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(viewModel.isRecordingVoiceMemo ? DexTheme.coral : .white.opacity(0.65))
                                Text(viewModel.isRecordingVoiceMemo ? "Recording..." : "Voice Memo")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer()
                                Circle()
                                    .fill(viewModel.isRecordingVoiceMemo ? DexTheme.coral : Color.white.opacity(0.18))
                                    .frame(width: 7, height: 7)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                viewModel.isRecordingVoiceMemo ? DexTheme.coral.opacity(0.16) : DexTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(viewModel.isRecordingVoiceMemo ? DexTheme.coral.opacity(0.65) : DexTheme.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.activeSerial == nil && !viewModel.isRecordingVoiceMemo)
                    }

                    Button {
                        viewModel.toggleMacAudioToPhone()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: viewModel.isMacAudioToPhoneActive ? "hifispeaker.2.fill" : "hifispeaker.2")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(viewModel.isMacAudioToPhoneActive ? DexTheme.emerald : DexTheme.cyan)
                            Text("Mac Audio → Phone (Wi-Fi)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            if let client = viewModel.macAudioClients.first {
                                let ppm = Int(((client.speed - 1.0) * 1_000_000).rounded())
                                let sign = ppm >= 0 ? "+" : ""
                                Text("\(client.bufferMs)ms · \(String(format: "%.0f", client.rttMs))ms RTT · \(sign)\(ppm)ppm")
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(DexTheme.emerald)
                            }
                            Circle()
                                .fill(viewModel.isMacAudioToPhoneActive ? DexTheme.emerald : Color.white.opacity(0.18))
                                .frame(width: 7, height: 7)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            viewModel.isMacAudioToPhoneActive ? DexTheme.emerald.opacity(0.16) : DexTheme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(viewModel.isMacAudioToPhoneActive ? DexTheme.emerald.opacity(0.65) : DexTheme.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.companionDeviceName == nil && !viewModel.isMacAudioToPhoneActive)
                    .opacity(viewModel.companionDeviceName == nil && !viewModel.isMacAudioToPhoneActive ? 0.45 : 1.0)

                    if let np = viewModel.nowPlaying {
                        HStack(spacing: 6) {
                            Image(systemName: "music.note")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(DexTheme.cyan)
                            Text("\(np.title) · \(np.artist)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.85))
                                .lineLimit(1)
                            Spacer()
                            Text(np.source)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(DexTheme.cyan)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            }

            if viewModel.activeSerial != nil {
                mediaControlStrip
            }

            if !viewModel.openAppNames.isEmpty {
                openAppWindowsCard
            }

            if !viewModel.receivedFromPhone.isEmpty {
                receivedFromPhoneCard
            }
        }
    }

    private var mediaControlStrip: some View {
        DexCard {
            HStack(spacing: 4) {
                Group {
                    Button { Task { await viewModel.wakePhoneScreen(true) } } label: { Image(systemName: "sun.max") }
                        .help("Wake Phone Screen")
                    Button { Task { await viewModel.wakePhoneScreen(false) } } label: { Image(systemName: "moon") }
                        .help("Sleep Phone Screen")

                    Divider().frame(height: 12)

                    Button { Task { await viewModel.sendMediaKey("KEYCODE_MEDIA_PREVIOUS") } } label: { Image(systemName: "backward.fill") }
                    Button { Task { await viewModel.sendMediaKey("KEYCODE_MEDIA_PLAY_PAUSE") } } label: { Image(systemName: "playpause.fill") }
                    Button { Task { await viewModel.sendMediaKey("KEYCODE_MEDIA_NEXT") } } label: { Image(systemName: "forward.fill") }

                    Divider().frame(height: 12)

                    Button { Task { await viewModel.sendMediaKey("KEYCODE_VOLUME_DOWN") } } label: { Image(systemName: "speaker.wave.1") }
                    Button { Task { await viewModel.sendMediaKey("KEYCODE_VOLUME_UP") } } label: { Image(systemName: "speaker.wave.3") }
                    Button { Task { await viewModel.sendMediaKey("KEYCODE_VOLUME_MUTE") } } label: { Image(systemName: "speaker.slash") }

                    Divider().frame(height: 12)

                    Button { Task { await viewModel.togglePhoneDarkMode() } } label: {
                        Image(systemName: viewModel.phoneDarkMode ? "moon.stars.fill" : "moon.stars")
                            .foregroundStyle(viewModel.phoneDarkMode ? DexTheme.cyan : .white.opacity(0.85))
                    }
                    .help("Toggle Phone Dark Mode")

                    Button { Task { await viewModel.togglePhoneDND() } } label: {
                        Image(systemName: viewModel.phoneDND ? "bell.slash.fill" : "bell.slash")
                            .foregroundStyle(viewModel.phoneDND ? DexTheme.amber : .white.opacity(0.85))
                    }
                    .help("Toggle Do Not Disturb")
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var openAppWindowsCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 6) {
                DexSectionHeader(title: "Open App Windows", icon: "macwindow.on.rectangle")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(viewModel.openAppNames.keys.sorted()), id: \.self) { pkg in
                            let name = viewModel.openAppNames[pkg] ?? pkg
                            HStack(spacing: 4) {
                                Button(name) { viewModel.focusAppWindow(pkg) }
                                    .buttonStyle(.plain)
                                    .font(.caption2.weight(.medium))
                                Button { viewModel.closeAppWindow(pkg) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(DexTheme.surfaceElevated, in: Capsule())
                            .overlay(Capsule().stroke(DexTheme.border, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private var receivedFromPhoneCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    DexSectionHeader(title: "Received from Samsung Galaxy", icon: "tray.and.arrow.down.fill")
                    Spacer()
                    Button {
                        viewModel.openMacDownloadsFolder()
                    } label: {
                        Label("Downloads", systemImage: "folder")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                ForEach(viewModel.receivedFromPhone.prefix(4)) { item in
                    HStack(spacing: 8) {
                        Image(systemName: item.isAPK ? "shippingbox.fill" : "doc.fill")
                            .font(.caption)
                            .foregroundStyle(item.isAPK ? DexTheme.emerald : DexTheme.cyan)
                        Text(item.name)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            viewModel.revealReceivedFile(item.url)
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.caption2)
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal in Finder")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 7))
                }
            }
        }
    }

    // MARK: - Tab 2: Display

    private var displayTab: some View {
        VStack(spacing: 10) {
            DexCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        DexSectionHeader(title: "Display & Stream", icon: "display")
                        Spacer()
                        Button("One UI 8 Optimal") {
                            viewModel.applyOneUI8OptimalPreset()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    HStack {
                        Text("Mode")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Picker("Mode", selection: $viewModel.config.displayMode) {
                            ForEach(DisplayMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }

                    HStack {
                        Text("Target Screen")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Picker("Target Screen", selection: $viewModel.config.targetDisplayName) {
                            ForEach(viewModel.availableDisplayNames, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }

                    if viewModel.config.targetDisplayName != "Auto" {
                        Toggle("Fullscreen on External Monitor", isOn: $viewModel.config.fullscreenOnExternalDisplay)
                            .font(.caption)
                            .toggleStyle(.checkbox)
                    }

                    if viewModel.config.displayMode == .virtualDesktop {
                        HStack {
                            Text("Preset")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Picker("Preset", selection: Binding(
                                get: { viewModel.config.preset },
                                set: { viewModel.config.applyPreset($0) }
                            )) {
                                ForEach(ResolutionPreset.allCases) { preset in
                                    Text(preset.rawValue).tag(preset)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                        }

                        HStack(spacing: 8) {
                            numericField("W", value: Binding(
                                get: { viewModel.config.width },
                                set: { viewModel.config.width = $0; viewModel.config.preset = .custom }
                            ))
                            numericField("H", value: Binding(
                                get: { viewModel.config.height },
                                set: { viewModel.config.height = $0; viewModel.config.preset = .custom }
                            ))
                            numericField("DPI", value: Binding(
                                get: { viewModel.config.dpi },
                                set: { viewModel.config.dpi = $0; viewModel.config.preset = .custom }
                            ))
                        }

                        HStack(spacing: 6) {
                            Text("Scale")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.6))
                            Spacer()
                            ForEach([160, 200, 240, 320], id: \.self) { dpiVal in
                                Button("\(dpiVal)") {
                                    viewModel.config.dpi = dpiVal
                                    viewModel.config.preset = .custom
                                }
                                .buttonStyle(.plain)
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    viewModel.config.dpi == dpiVal ? DexTheme.cyan.opacity(0.24) : DexTheme.surfaceElevated,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(
                                        viewModel.config.dpi == dpiVal ? DexTheme.cyan : DexTheme.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                            }
                        }
                    } else if viewModel.config.displayMode == .camera {
                        HStack {
                            Text("Camera")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Picker("Camera", selection: $viewModel.config.cameraFacing) {
                                ForEach(CameraFacing.allCases) { facing in
                                    Text(facing.label).tag(facing)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                        }
                    } else if viewModel.config.displayMode == .dexDisplayID {
                        HStack {
                            Text("DeX Display ID")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            TextField("ID", value: $viewModel.config.dexDisplayID, format: .number.grouping(.never))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 70)
                                .controlSize(.small)
                        }
                    }

                    HStack {
                        Text("Bitrate: \(viewModel.config.bitrateMbps) Mbps")
                            .font(.caption)
                            .frame(width: 112, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(viewModel.config.bitrateMbps) },
                                set: { viewModel.config.bitrateMbps = Int($0); viewModel.config.preset = .custom }
                            ),
                            in: 2...20,
                            step: 1
                        )
                        .controlSize(.small)
                    }

                    HStack(spacing: 10) {
                        Picker("Codec", selection: $viewModel.config.codec) {
                            ForEach(VideoCodec.allCases) { codec in
                                Text(codec.label).tag(codec)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)

                        Picker("FPS", selection: $viewModel.config.maxFPS) {
                            Text("30 fps").tag(30)
                            Text("60 fps").tag(60)
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 85)
                    }
                }
            }

            DexCard {
                VStack(alignment: .leading, spacing: 8) {
                    DexSectionHeader(title: "Input & Behavior", icon: "slider.horizontal.3")

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                        DexToggleChip(
                            title: "HID Keys",
                            icon: "keyboard",
                            isOn: $viewModel.config.hidKeyboard,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                        DexToggleChip(
                            title: "Desktop Clicks",
                            icon: "cursorarrow.click.2",
                            isOn: $viewModel.config.desktopMouseBindings,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                        .help("Right-click opens DeX context menus & Middle-click opens tabs. Hold Shift+Right-click for Back.")
                        DexToggleChip(
                            title: "Screen Off",
                            icon: "iphone.slash",
                            isOn: $viewModel.config.turnScreenOff,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                        DexToggleChip(
                            title: "Keep Awake",
                            icon: "sun.max",
                            isOn: $viewModel.config.stayAwake,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                        DexToggleChip(
                            title: "Hide Touch KB",
                            icon: "keyboard.chevron.compact.down",
                            isOn: $viewModel.config.hideOnScreenKeyboard,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                        DexToggleChip(
                            title: "Record MP4",
                            icon: "record.circle",
                            isOn: $viewModel.config.recordSession,
                            activeColor: DexTheme.coral
                        )
                        DexToggleChip(
                            title: "Flex Display",
                            icon: "arrow.up.left.and.arrow.down.right",
                            isOn: $viewModel.config.flexDisplay,
                            isDisabled: viewModel.config.displayMode != .virtualDesktop
                        )
                        DexToggleChip(
                            title: "Keep Apps",
                            icon: "square.stack.3d.up",
                            isOn: $viewModel.config.keepVirtualDisplayAppsOnClose,
                            isDisabled: viewModel.config.displayMode != .virtualDesktop
                        )
                        DexToggleChip(
                            title: "Borderless",
                            icon: "rectangle.dashed",
                            isOn: $viewModel.config.borderlessWindow,
                            isDisabled: viewModel.config.displayMode == .camera
                        )
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 4) {
                            Text("Pointer")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            Stepper("\(viewModel.config.androidPointerSpeed)", value: $viewModel.config.androidPointerSpeed, in: -7...7)
                                .font(.caption2.monospacedDigit())
                                .onChange(of: viewModel.config.androidPointerSpeed) { _, _ in
                                    viewModel.applyAndroidPointerTuning()
                                }
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Text("Scroll")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            Stepper("\(viewModel.config.androidScrollSpeed)", value: $viewModel.config.androidScrollSpeed, in: 1...5)
                                .font(.caption2.monospacedDigit())
                                .onChange(of: viewModel.config.androidScrollSpeed) { _, _ in
                                    viewModel.applyAndroidPointerTuning()
                                }
                        }
                    }
                    .padding(.top, 2)
                }
            }

            DexCard {
                VStack(alignment: .leading, spacing: 10) {
                    DexSectionHeader(title: "Android 16 Desktop", icon: "macwindow.on.rectangle")

                    HStack(spacing: 8) {
                        DexTileButton(
                            title: "Left ½",
                            icon: "rectangle.lefthalf.filled",
                            isDisabled: viewModel.activeSerial == nil
                        ) { viewModel.snapAndroidWindow(.left) }
                        DexTileButton(
                            title: "Right ½",
                            icon: "rectangle.righthalf.filled",
                            isDisabled: viewModel.activeSerial == nil
                        ) { viewModel.snapAndroidWindow(.right) }
                        DexTileButton(
                            title: "Full",
                            icon: "arrow.up.left.and.arrow.down.right",
                            isDisabled: viewModel.activeSerial == nil
                        ) { viewModel.snapAndroidWindow(.maximize) }
                        DexTileButton(
                            title: "Pull App",
                            icon: "iphone.and.arrow.forward",
                            isDisabled: viewModel.activeSerial == nil
                        ) { viewModel.pullPhoneAppToDex() }
                    }

                    HStack(spacing: 8) {
                        Button {
                            viewModel.adjustLiveDexDPI(delta: -20)
                        } label: {
                            Label("DPI −", systemImage: "minus.magnifyingglass")
                                .font(.caption2.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.activeSerial == nil)

                        Button {
                            viewModel.adjustLiveDexDPI(delta: 20)
                        } label: {
                            Label("DPI +", systemImage: "plus.magnifyingglass")
                                .font(.caption2.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.activeSerial == nil)

                        Button {
                            viewModel.forceTopAndroidWindowResizable()
                        } label: {
                            Label("Unlock", systemImage: "arrow.up.backward.and.arrow.down.forward")
                                .font(.caption2.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.activeSerial == nil)

                        Button {
                            viewModel.toggleAndroidWindowBlur()
                        } label: {
                            Label(viewModel.isAndroidBlurDisabled ? "Blur Off" : "Blur On", systemImage: "sparkles")
                                .font(.caption2.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(viewModel.isAndroidBlurDisabled ? DexTheme.emerald : DexTheme.cyan)
                        .disabled(viewModel.activeSerial == nil)
                    }

                    Button {
                        viewModel.openPhysicalKeyboardSettings()
                    } label: {
                        Label("Physical Keyboard Layout (Set AZERTY / French)", systemImage: "keyboard")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.activeSerial == nil)

                    Button {
                        viewModel.fixPhoneUIAndGestures()
                    } label: {
                        Label("Fix Phone Notification Shade & Back Gestures", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.activeSerial == nil)
                }
            }
        }
    }

    // MARK: - Tab 3: System & QR

    private var systemTab: some View {
        VStack(spacing: 10) {
            SettingsView(viewModel: viewModel)

            HStack {
                Button {
                    viewModel.showLogs.toggle()
                } label: {
                    Label(viewModel.showLogs ? "Hide Logs" : "Show Logs (\(viewModel.logs.count))", systemImage: "terminal")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button {
                    viewModel.copyCommandToClipboard()
                } label: {
                    Label("Copy Cmd", systemImage: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            if viewModel.showLogs {
                LogDrawerView(viewModel: viewModel)
            }
        }
    }

    // MARK: - Helpers

    private func numericField(_ label: String, value: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            TextField(label, value: value, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
        }
    }

    private func latencyBadge(_ ms: Int) -> some View {
        let color: Color = ms < 25 ? DexTheme.emerald : (ms < 60 ? DexTheme.amber : DexTheme.coral)
        return HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(ms)ms")
                .font(.caption2.monospacedDigit().weight(.semibold))
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(DexTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().stroke(DexTheme.border, lineWidth: 1))
        .help("Hotspot round-trip latency")
    }

    private func batteryBadge(_ telemetry: PhoneTelemetry) -> some View {
        let isHot = (telemetry.temperatureC ?? 0) >= 42.0
        let isLow = telemetry.batteryLevel <= 20 && !telemetry.isCharging
        return HStack(spacing: 3) {
            Image(systemName: telemetry.isCharging ? "battery.100.bolt" : "battery.75")
                .font(.caption2)
            Text("\(telemetry.batteryLevel)%")
                .font(.caption2.monospacedDigit().weight(.semibold))
            if let temp = telemetry.temperatureC {
                Text("· \(Int(temp.rounded()))°C")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(isHot ? DexTheme.coral : .white.opacity(0.7))
            }
        }
        .foregroundStyle(isHot ? DexTheme.coral : (isLow ? DexTheme.amber : .white.opacity(0.85)))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(DexTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().stroke(DexTheme.border, lineWidth: 1))
        .help("Samsung Galaxy Battery & Temperature")
    }

    @ViewBuilder
    private var statusDot: some View {
        switch viewModel.status {
        case .idle:
            if viewModel.companionDeviceName != nil {
                Circle()
                    .fill(viewModel.companionTransport == .tunnel ? DexTheme.cyan : DexTheme.emerald)
                    .frame(width: 9, height: 9)
                    .shadow(color: (viewModel.companionTransport == .tunnel ? DexTheme.cyan : DexTheme.emerald).opacity(0.8), radius: 4)
            } else if viewModel.isRemoteTunnelActive && viewModel.remoteTunnelURL != nil {
                Circle()
                    .fill(DexTheme.amber)
                    .frame(width: 9, height: 9)
            } else {
                Circle().fill(.white.opacity(0.35)).frame(width: 9, height: 9)
            }
        case .waitingForPhone, .launchingScrcpy:
            ProgressView().controlSize(.small)
        case .running:
            Circle()
                .fill(DexTheme.emerald)
                .frame(width: 9, height: 9)
                .shadow(color: DexTheme.emerald.opacity(0.8), radius: 4)
        case .error:
            Circle().fill(DexTheme.coral).frame(width: 9, height: 9)
        }
    }

    private var bottomStatusBar: some View {
        HStack(spacing: 8) {
            // Single unambiguous primary link indicator (USB / DeX > Wi-Fi > Cloudflare > Offline)
            HStack(spacing: 5) {
                let isDex = viewModel.activeSerial != nil && viewModel.status.isBusy
                let isCompanion = viewModel.companionDeviceName != nil
                let isTunnel = viewModel.companionTransport == .tunnel
                let color: Color = isDex ? DexTheme.emerald : (isCompanion ? (isTunnel ? DexTheme.cyan : DexTheme.emerald) : (viewModel.isRemoteTunnelActive ? DexTheme.amber : .white.opacity(0.35)))
                let label: String = isDex ? "DeX Active" : (isCompanion ? (isTunnel ? "Cloudflare" : "Wi-Fi") : (viewModel.isRemoteTunnelActive ? "Standby" : "Offline"))
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
            }

            Divider().frame(height: 10).overlay(DexTheme.border)

            // Cloudflare indicator — quietly reads "CF Standby" while direct Wi-Fi/DeX owns the link
            Button {
                viewModel.toggleRemoteTunnel()
            } label: {
                let hasDirectLink = (viewModel.activeSerial != nil && viewModel.status.isBusy) || (viewModel.companionDeviceName != nil && viewModel.companionTransport == .wifi)
                let cfLabel: String = {
                    if !viewModel.isRemoteTunnelActive { return "CF Off" }
                    if viewModel.remoteTunnelURL == nil { return "CF..." }
                    return hasDirectLink ? "CF Standby" : "CF Live"
                }()
                let cfColor: Color = {
                    if !viewModel.isRemoteTunnelActive { return .white.opacity(0.45) }
                    if viewModel.remoteTunnelURL == nil { return DexTheme.amber }
                    return hasDirectLink ? .white.opacity(0.6) : DexTheme.cyan
                }()
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(cfColor)
                    Text(cfLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .buttonStyle(.plain)
            .help("Toggle Cloudflare Remote Link")

            Divider().frame(height: 10).overlay(DexTheme.border)

            // Clipboard sync indicator
            HStack(spacing: 4) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(viewModel.config.autoClipboardSync && viewModel.companionDeviceName != nil ? DexTheme.emerald : .white.opacity(0.45))
                if let preview = viewModel.lastClipPreview, let dir = viewModel.lastClipDirection {
                    Text("\(dir == "Phone → Mac" ? "↓" : "↑") \(preview)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                } else {
                    Text(viewModel.config.autoClipboardSync ? "Clip Ready" : "Clip Manual")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(DexTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(DexTheme.borderSubtle, lineWidth: 1))
    }

    private var stopButtonTitle: String {
        switch viewModel.status {
        case .waitingForPhone: return "Cancel Waiting"
        case .launchingScrcpy, .running: return "Stop DeX Session"
        default: return "Stop"
        }
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }
                Task { @MainActor in
                    await viewModel.sendFiles([url])
                }
            }
        }
        return true
    }
}
