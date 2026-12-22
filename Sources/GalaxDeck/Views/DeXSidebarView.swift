import SwiftUI

struct DeXSidebarView: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var viewModel: BridgeViewModel
    let mode: SidebarDisplayMode
    let onSetMode: (SidebarDisplayMode) -> Void
    var onDragPill: ((CGSize, Bool) -> Void)? = nil
    @State private var isHoveringPill = false

    var body: some View {
        Group {
            switch mode {
            case .floatingOrb:
                floatingPill
            case .collapsedRail:
                collapsedRail
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .background(DexTheme.canvas.opacity(0.84), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(DexTheme.border, lineWidth: 1)
                    )
            case .expandedDrawer:
                expandedDrawer
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .background(DexTheme.canvas.opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(DexTheme.border, lineWidth: 1)
                    )
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Sleek frosted-glass pill for fullscreen DeX — dims subtly when idle so it stays
    /// unobtrusive, brightens on hover, and expands cleanly on tap.
    private var floatingPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 7, height: 7)
                .shadow(color: statusDotColor.opacity(0.8), radius: 3)

            if let telemetry = viewModel.telemetry {
                Text("\(telemetry.batteryLevel)%")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
            } else {
                Text("DeX")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }

            Button {
                onSetMode(.collapsedRail)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(DexTheme.primaryGradient, in: Circle())
            }
            .buttonStyle(.plain)
            .help("Open DeX Sidebar · Drag pill to reposition")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(width: 96, height: 34)
        .background(.ultraThinMaterial, in: Capsule())
        .background(DexTheme.canvas.opacity(isHoveringPill ? 0.88 : 0.56), in: Capsule())
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [
                            DexTheme.cyan.opacity(isHoveringPill ? 0.9 : 0.48),
                            DexTheme.sapphire.opacity(isHoveringPill ? 0.85 : 0.35)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
        .opacity(isHoveringPill ? 1.0 : 0.72)
        .scaleEffect(isHoveringPill ? 1.03 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isHoveringPill)
        .onHover { hovering in
            isHoveringPill = hovering
        }
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { value in
                    onDragPill?(value.translation, false)
                }
                .onEnded { value in
                    onDragPill?(value.translation, true)
                }
        )
    }

    private var statusDotColor: Color {
        if let telemetry = viewModel.telemetry, telemetry.batteryLevel <= 20 && !telemetry.isCharging {
            return DexTheme.amber
        }
        return DexTheme.emerald
    }

    private var collapsedRail: some View {
        VStack(spacing: 8) {
            // Header controls: Expand + Shrink to Pill
            VStack(spacing: 6) {
                Button { onSetMode(.expandedDrawer) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(DexTheme.primaryGradient)
                            .frame(width: 36, height: 28)
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .help("Expand Full DeX Controls")

                Button { onSetMode(.floatingOrb) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(DexTheme.cyan)
                    .frame(width: 36, height: 18)
                    .background(DexTheme.surfaceElevated.opacity(0.65), in: Capsule())
                    .overlay(Capsule().stroke(DexTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Shrink to Floating Pill")
            }

            if let telemetry = viewModel.telemetry {
                Text("\(telemetry.batteryLevel)%")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(statusDotColor)
            } else {
                Circle()
                    .fill(DexTheme.emerald)
                    .frame(width: 7, height: 7)
            }

            Divider().overlay(DexTheme.border).frame(width: 28)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 6) {
                    railIcon("camera.viewfinder", help: "Snap DeX Screenshot (⌘⇧S)") {
                        Task { await viewModel.captureInstantScreenshot() }
                    }

                    HStack(spacing: 4) {
                        miniRailIcon("folder.fill", help: "Phone Files Browser") {
                            NSApp.activate(ignoringOtherApps: true)
                            openWindow(id: "phone-files")
                        }
                        miniRailIcon("square.and.arrow.up", help: "Send File or APK to Samsung Galaxy") {
                            viewModel.pickAndSendFiles()
                        }
                    }

                    Divider().overlay(DexTheme.border).frame(width: 30).padding(.vertical, 1)

                    HStack(spacing: 4) {
                        miniRailIcon(audioIcon, help: "Audio: \(viewModel.config.audioRoute.rawValue) (Click to cycle)") {
                            let next: AudioRoute = switch viewModel.config.audioRoute {
                            case .mac: .phone
                            case .phone: .both
                            case .both: .mac
                            }
                            viewModel.setAudioRoute(next)
                        }
                        miniRailIcon(
                            viewModel.isMacAudioToPhoneActive ? "hifispeaker.2.fill" : "hifispeaker.2",
                            tint: viewModel.isMacAudioToPhoneActive ? DexTheme.emerald : .white.opacity(0.88),
                            isActive: viewModel.isMacAudioToPhoneActive,
                            help: "Mac Audio → Phone (Wi-Fi)"
                        ) {
                            viewModel.toggleMacAudioToPhone()
                        }
                    }

                    HStack(spacing: 4) {
                        miniRailIcon(
                            viewModel.isPhoneMicActive ? "mic.fill" : "mic",
                            isActive: viewModel.isPhoneMicActive,
                            help: viewModel.isPhoneMicActive ? "Phone Mic Active (Click to switch to Mac)" : "Use Phone Mic"
                        ) {
                            viewModel.togglePhoneMic()
                        }
                        miniRailIcon(
                            viewModel.isPrivacyShieldOn ? "eye.slash.fill" : "eye",
                            tint: viewModel.isPrivacyShieldOn ? DexTheme.amber : .white.opacity(0.88),
                            isActive: viewModel.isPrivacyShieldOn,
                            help: "Privacy Shield (⌘⇧P)"
                        ) {
                            viewModel.togglePrivacyShield()
                        }
                    }

                    railIcon("playpause.fill", help: "Media Play / Pause") {
                        Task { await viewModel.sendMediaKey("KEYCODE_MEDIA_PLAY_PAUSE") }
                    }

                    Divider().overlay(DexTheme.border).frame(width: 30).padding(.vertical, 1)

                    HStack(spacing: 4) {
                        miniRailIcon("plus.magnifyingglass", tint: DexTheme.cyan, help: "Zoom In DeX App (Ctrl +)") {
                            viewModel.zoomDex(zoomIn: true)
                        }
                        miniRailIcon("minus.magnifyingglass", tint: DexTheme.cyan, help: "Zoom Out DeX App (Ctrl -)") {
                            viewModel.zoomDex(zoomIn: false)
                        }
                    }

                    HStack(spacing: 4) {
                        miniRailIcon("rectangle.lefthalf.filled", help: "Snap Android Window Left ½") {
                            viewModel.snapAndroidWindow(.left)
                        }
                        miniRailIcon("rectangle.righthalf.filled", help: "Snap Android Window Right ½") {
                            viewModel.snapAndroidWindow(.right)
                        }
                    }

                    HStack(spacing: 4) {
                        miniRailIcon("arrow.up.left.and.arrow.down.right", help: "Maximize Android Window") {
                            viewModel.snapAndroidWindow(.maximize)
                        }
                        miniRailIcon("iphone.and.arrow.forward", help: "Pull Phone App to DeX") {
                            viewModel.pullPhoneAppToDex()
                        }
                    }

                    if !viewModel.runningDexApps.isEmpty {
                        Divider().overlay(DexTheme.border).frame(width: 30).padding(.vertical, 1)

                        let apps = viewModel.runningDexApps
                        ForEach(Array(stride(from: 0, to: apps.count, by: 2)), id: \.self) { idx in
                            HStack(spacing: 4) {
                                runningAppTile(apps[idx])
                                if idx + 1 < apps.count {
                                    runningAppTile(apps[idx + 1])
                                } else {
                                    Color.clear.frame(width: 23, height: 26)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Divider().overlay(DexTheme.border).frame(width: 30)

            railIcon("stop.fill", tint: DexTheme.coral, help: "Stop DeX Session") {
                viewModel.stopSession()
            }
        }
        .padding(.vertical, 9)
        .frame(width: 64)
    }

    private var expandedDrawer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 7, height: 7)
                Label("DeX Control Center", systemImage: "sidebar.left")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DexTheme.cyan)
                Spacer()
                Button { onSetMode(.floatingOrb) } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DexTheme.cyan.opacity(0.9))
                }
                .buttonStyle(.borderless)
                .help("Shrink to Floating Pill")

                Button { onSetMode(.collapsedRail) } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .buttonStyle(.borderless)
                .help("Collapse to Icon Rail")
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Divider().overlay(DexTheme.borderSubtle)

            if !viewModel.runningDexApps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.runningDexApps) { app in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(app.isVisible ? DexTheme.emerald : Color.white.opacity(0.28))
                                    .frame(width: 6, height: 6)
                                Button {
                                    viewModel.focusDexApp(app)
                                } label: {
                                    Text(app.displayName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(app.isVisible ? 1.0 : 0.78))
                                }
                                .buttonStyle(.plain)
                                Button {
                                    viewModel.closeDexApp(app)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                                .help("Close \(app.displayName)")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                app.isVisible ? DexTheme.cyan.opacity(0.18) : DexTheme.surfaceElevated.opacity(0.75),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .stroke(app.isVisible ? DexTheme.cyan.opacity(0.55) : DexTheme.borderSubtle, lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                Divider().overlay(DexTheme.borderSubtle)
            }

            ScrollView {
                PopoverView(viewModel: viewModel)
            }
        }
        .frame(width: 404)
    }

    private var audioIcon: String {
        switch viewModel.config.audioRoute {
        case .mac: return "laptopcomputer"
        case .phone: return "iphone"
        case .both: return "speaker.wave.2.fill"
        }
    }

    private func railIcon(
        _ systemName: String,
        tint: Color = .white.opacity(0.88),
        isActive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isActive ? DexTheme.cyan : tint)
                .frame(width: 48, height: 28)
                .background(
                    isActive ? DexTheme.cyan.opacity(0.20) : DexTheme.surfaceElevated.opacity(0.72),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isActive ? DexTheme.cyan.opacity(0.6) : DexTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func miniRailIcon(
        _ systemName: String,
        tint: Color = .white.opacity(0.88),
        isActive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? DexTheme.cyan : tint)
                .frame(width: 23, height: 26)
                .background(
                    isActive ? DexTheme.cyan.opacity(0.20) : DexTheme.surfaceElevated.opacity(0.72),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isActive ? DexTheme.cyan.opacity(0.6) : DexTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func runningAppTile(_ app: RunningDexApp) -> some View {
        Button {
            viewModel.focusDexApp(app)
        } label: {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let symbol = app.symbolName {
                        Image(systemName: symbol)
                            .font(.system(size: 10.5, weight: .semibold))
                    } else {
                        Text(app.shortBadge)
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    }
                }
                .foregroundStyle(app.isVisible ? DexTheme.cyan : .white.opacity(0.85))
                .frame(width: 23, height: 26)
                .background(
                    app.isVisible ? DexTheme.cyan.opacity(0.20) : DexTheme.surfaceElevated.opacity(0.72),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(app.isVisible ? DexTheme.cyan.opacity(0.65) : DexTheme.borderSubtle, lineWidth: 1)
                )

                if app.isVisible {
                    Circle()
                        .fill(DexTheme.emerald)
                        .frame(width: 5, height: 5)
                        .offset(x: -2, y: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .help("\(app.displayName) (Click to focus · Right-click to close)")
        .contextMenu {
            Button("Focus \(app.displayName)") { viewModel.focusDexApp(app) }
            Button("Close \(app.displayName)", role: .destructive) { viewModel.closeDexApp(app) }
        }
    }
}
