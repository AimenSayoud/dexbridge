import AppKit
import CoreAudio
import SwiftUI

struct AudioConsoleView: View {
    @Bindable var viewModel: BridgeViewModel

    private var hasBlackHole: Bool {
        viewModel.audioInputDevices.contains(where: \.isBlackHole)
    }

    private var activeClient: AudioClientSnapshot? {
        viewModel.macAudioClients.first
    }

    var body: some View {
        VStack(spacing: 10) {
            heroAudioCard
            if let warn = viewModel.audioLoopWarning {
                warningCard(title: "Feedback Loop Guard Active", body: warn, color: DexTheme.amber)
            }
            if let err = viewModel.audioProblem {
                warningCard(title: "Audio Notice", body: err, color: DexTheme.coral)
            }
            directionAndMetersCard
            captureSourceCard
            if viewModel.config.audioSourceKind == .blackhole {
                monitorCard
            }
            upstreamOutputCard
            permissionsCard
        }
        .onAppear {
            viewModel.refreshAudioDevices()
        }
    }

    // MARK: - Hero Status & Master Toggle

    private var heroAudioCard: some View {
        DexCard(isHighlighted: viewModel.isMacAudioToPhoneActive) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(viewModel.isMacAudioToPhoneActive
                              ? (activeClient != nil ? DexTheme.emerald : DexTheme.amber)
                              : .white.opacity(0.35))
                        .frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(heroHeadline)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        HStack(spacing: 5) {
                            DexMetricPill(
                                icon: viewModel.config.audioSourceKind.symbol,
                                value: viewModel.config.audioSourceKind.shortTitle,
                                color: DexTheme.cyan
                            )
                            if let c = activeClient {
                                DexMetricPill(
                                    icon: c.isUSB ? "cable.connector" : "wifi",
                                    value: c.isUSB ? "USB :47896" : "Wi-Fi :47896",
                                    color: DexTheme.emerald
                                )
                            } else {
                                DexMetricPill(icon: "dot.radiowaves.left.and.right", value: "TCP :47896")
                            }
                            if viewModel.activeAudioUpStream != nil {
                                DexMetricPill(icon: "mic.fill", value: "Phone In", color: DexTheme.cyan)
                            }
                        }
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Button {
                        viewModel.toggleMacAudioToPhone()
                    } label: {
                        Label(
                            viewModel.isMacAudioToPhoneActive ? "Stop Audio Engine" : "Start Audio Engine",
                            systemImage: viewModel.isMacAudioToPhoneActive ? "stop.fill" : "waveform"
                        )
                    }
                    .buttonStyle(DexPrimaryButtonStyle(
                        gradient: viewModel.isMacAudioToPhoneActive ? DexTheme.dangerGradient : DexTheme.primaryGradient
                    ))

                    Button {
                        viewModel.toggleAudioTestTone()
                    } label: {
                        Image(systemName: viewModel.isAudioTestToneActive ? "bell.slash.fill" : "tuningfork")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(viewModel.isAudioTestToneActive ? DexTheme.amber : .white.opacity(0.85))
                            .frame(width: 34, height: 34)
                            .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(DexTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("Play 440 Hz Test Tone (no permission needed)")
                }
            }
        }
    }

    private var heroHeadline: String {
        guard viewModel.isMacAudioToPhoneActive else { return "Audio Engine Stopped" }
        if let c = activeClient {
            return "Streaming to \(c.name)"
        }
        return "Waiting for Phone on :47896..."
    }

    // MARK: - Direction & Live Meters

    private var directionAndMetersCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 8) {
                DexSectionHeader(title: "Direction & Live Telemetry", icon: "arrow.left.arrow.right")

                HStack(spacing: 6) {
                    directionButton(
                        title: "Mac → Phone",
                        icon: "speaker.wave.2.fill",
                        active: viewModel.audioMode.down && viewModel.audioMode.up == .off
                    ) {
                        viewModel.setDuplexAudioMode(AudioStreamMode(down: true, up: .off))
                    }
                    directionButton(
                        title: "Phone Mic",
                        icon: "mic.fill",
                        active: !viewModel.audioMode.down && viewModel.audioMode.up == .mic
                    ) {
                        viewModel.setDuplexAudioMode(AudioStreamMode(down: false, up: .mic))
                    }
                    directionButton(
                        title: "Both Ways",
                        icon: "arrow.left.arrow.right",
                        active: viewModel.audioMode.down && viewModel.audioMode.up == .mic
                    ) {
                        viewModel.setDuplexAudioMode(AudioStreamMode(down: true, up: .mic))
                    }
                }

                // Peak meters
                VStack(spacing: 5) {
                    levelBar(label: "OUT", level: viewModel.audioDownLevel, color: DexTheme.cyan)
                    levelBar(label: "IN ", level: viewModel.audioUpLevel, color: DexTheme.emerald)
                }

                if let c = activeClient {
                    let ppm = Int(((c.speed - 1.0) * 1_000_000).rounded())
                    HStack(spacing: 6) {
                        metricChip("RTT", String(format: "%.1f ms", c.rttMs))
                        metricChip("BUF", "\(c.bufferMs) ms")
                        metricChip("DRIFT", "\(ppm) ppm")
                        metricChip("LOST", "\(c.lost)")
                    }
                }
            }
        }
    }

    // MARK: - Capture Source (BlackHole 2ch Primary!)

    private var captureSourceCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    DexSectionHeader(title: "Capture Source (Mac → Phone)", icon: "waveform.path.ecg")
                    Spacer()
                    Button {
                        viewModel.refreshAudioDevices()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .buttonStyle(.borderless)
                    .help("Refresh Core Audio devices")
                }

                HStack(spacing: 6) {
                    ForEach(AudioCaptureSourceKind.allCases) { kind in
                        let selected = viewModel.config.audioSourceKind == kind
                        Button {
                            viewModel.selectAudioSourceKind(kind)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: kind.symbol)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(kind.shortTitle)
                                    .font(.system(size: 10, weight: .semibold))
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

                Text(viewModel.config.audioSourceKind.summary)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))

                if viewModel.config.audioSourceKind != .system {
                    HStack {
                        Text("Input")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Picker("Input Device", selection: $viewModel.selectedAudioInputID) {
                            ForEach(viewModel.audioInputDevices) { dev in
                                Text("\(dev.name) (\(dev.channels)ch)").tag(Optional(dev.id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }
                }

                if viewModel.config.audioSourceKind == .blackhole && !hasBlackHole {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(DexTheme.amber)
                            .font(.caption2)
                        Text("BlackHole 2ch not detected — run: brew install blackhole-2ch")
                            .font(.system(size: 10))
                            .foregroundStyle(DexTheme.amber)
                    }
                }

                Toggle("Prefer USB tunnel (adb reverse tcp:47896)", isOn: $viewModel.config.audioPreferUSB)
                    .font(.caption2)
                    .toggleStyle(.checkbox)
            }
        }
    }

    // MARK: - Local Monitor (for BlackHole)

    private var monitorCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    DexSectionHeader(title: "Hear on Mac Too (Monitor)", icon: "hifispeaker.fill")
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { viewModel.config.audioMonitor },
                        set: { viewModel.setAudioMonitorEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }

                if viewModel.config.audioMonitor {
                    HStack {
                        Text("Output")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Picker("Monitor Output", selection: $viewModel.selectedMonitorOutputID) {
                            Text("Default Speakers").tag(Optional<AudioDeviceID>.none)
                            ForEach(viewModel.audioMonitorOutputDevices) { dev in
                                Text(dev.name).tag(Optional(dev.id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }

                    HStack {
                        Text("Volume")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                        Slider(value: Binding(
                            get: { viewModel.config.audioMonitorVolume },
                            set: { viewModel.setAudioMonitorVolume($0) }
                        ), in: 0...1)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: - Upstream (Phone -> Mac) Output

    private var upstreamOutputCard: some View {
        DexCard {
            VStack(alignment: .leading, spacing: 7) {
                DexSectionHeader(title: "Phone Audio Output (Upstream)", icon: "arrow.down.left.circle.fill")

                HStack {
                    Text("Route To")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Picker("Upstream Output", selection: Binding(
                        get: { viewModel.selectedUpstreamOutputID },
                        set: { viewModel.setAudioUpstreamOutputID($0) }
                    )) {
                        Text("Default Output").tag(Optional<AudioDeviceID>.none)
                        ForEach(viewModel.audioAllOutputDevices) { dev in
                            Text(dev.isBlackHole ? "\(dev.name) (Virtual Mic)" : dev.name)
                                .tag(Optional(dev.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }

                HStack {
                    Text("Gain")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Slider(value: Binding(
                        get: { viewModel.config.audioUpstreamVolume },
                        set: { viewModel.setAudioUpstreamVolume($0) }
                    ), in: 0...1)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Permissions Quick Links

    private var permissionsCard: some View {
        DexCard {
            HStack(spacing: 6) {
                Button("Mic Privacy") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("Screen Privacy") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button("Sound Output") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.sound") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Spacer()
            }
        }
    }

    // MARK: - Helpers

    private func directionButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? .white : .white.opacity(0.65))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                active ? DexTheme.cyan.opacity(0.22) : DexTheme.surfaceElevated,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(active ? DexTheme.cyan : DexTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func levelBar(label: String, level: Float, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 24, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(color)
                        .frame(width: max(2, geo.size.width * CGFloat(min(1, max(0, level)))))
                }
            }
            .frame(height: 6)
        }
    }

    private func metricChip(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(DexTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func warningCard(title: String, body: String, color: Color) -> some View {
        DexCard {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(color)
                    .font(.caption)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(color)
                    Text(body)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
            }
        }
    }
}
