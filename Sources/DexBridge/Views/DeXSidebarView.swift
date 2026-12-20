import SwiftUI

struct DeXSidebarView: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var viewModel: BridgeViewModel
    let mode: SidebarDisplayMode
    let onSetMode: (SidebarDisplayMode) -> Void
    @State private var isHoveringOrb = false

    var body: some View {
        Group {
            switch mode {
            case .floatingOrb:
                floatingOrb
            case .collapsedRail:
                collapsedRail
                    .background(DexTheme.canvas.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(DexTheme.border, lineWidth: 1)
                    )
            case .expandedDrawer:
                expandedDrawer
                    .background(DexTheme.canvas.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(DexTheme.border, lineWidth: 1)
                    )
            }
        }
        .preferredColorScheme(.dark)
    }

    private var floatingOrb: some View {
        ZStack {
            Circle()
                .fill(DexTheme.canvas.opacity(isHoveringOrb ? 0.88 : 0.48))
                .overlay(
                    Circle()
                        .stroke(DexTheme.cyan.opacity(isHoveringOrb ? 0.85 : 0.45), lineWidth: 1.5)
                )
            Button {
                onSetMode(.collapsedRail)
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(isHoveringOrb ? 1.0 : 0.82))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Click to expand DeX Sidebar · Drag ring to move")
        }
        .frame(width: 46, height: 46)
        .onHover { hovering in
            isHoveringOrb = hovering
        }
    }

    private var collapsedRail: some View {
        VStack(spacing: 9) {
            Button { onSetMode(.expandedDrawer) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DexTheme.primaryGradient)
                        .frame(width: 32, height: 28)
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .help("Expand DeX Controls")

            Button { onSetMode(.floatingOrb) } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DexTheme.cyan.opacity(0.85))
                    .frame(width: 28, height: 18)
            }
            .buttonStyle(.plain)
            .help("Shrink to Floating Transparent Icon")

            if let telemetry = viewModel.telemetry {
                Text("\(telemetry.batteryLevel)%")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(telemetry.batteryLevel <= 20 && !telemetry.isCharging ? DexTheme.amber : DexTheme.emerald)
            } else {
                Circle()
                    .fill(DexTheme.emerald)
                    .frame(width: 7, height: 7)
            }

            Divider().overlay(DexTheme.border).frame(width: 24)

            railIcon("camera.viewfinder", help: "Snap DeX Screenshot (⌘⇧S)") {
                Task { await viewModel.captureInstantScreenshot() }
            }

            railIcon("folder.fill", help: "Phone Files Browser") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "phone-files")
            }

            railIcon("square.and.arrow.up", help: "Send File or APK to S22 Plus") {
                viewModel.pickAndSendFiles()
            }

            railIcon(audioIcon, help: "Audio: \(viewModel.config.audioRoute.rawValue) (Click to cycle)") {
                let next: AudioRoute = switch viewModel.config.audioRoute {
                case .mac: .phone
                case .phone: .both
                case .both: .mac
                }
                viewModel.setAudioRoute(next)
            }

            railIcon(
                viewModel.isPhoneMicActive ? "mic.fill" : "mic",
                isActive: viewModel.isPhoneMicActive,
                help: viewModel.isPhoneMicActive ? "Phone Mic Active (Click to switch to Mac)" : "Use Phone Mic"
            ) {
                viewModel.togglePhoneMic()
            }

            railIcon(
                viewModel.isPrivacyShieldOn ? "eye.slash.fill" : "eye",
                tint: viewModel.isPrivacyShieldOn ? DexTheme.amber : .white.opacity(0.88),
                isActive: viewModel.isPrivacyShieldOn,
                help: "Privacy Shield (⌘⇧P)"
            ) {
                viewModel.togglePrivacyShield()
            }

            railIcon("playpause.fill", help: "Media Play / Pause") {
                Task { await viewModel.sendMediaKey("KEYCODE_MEDIA_PLAY_PAUSE") }
            }

            Divider().overlay(DexTheme.border).frame(width: 24)

            railIcon("rectangle.lefthalf.filled", help: "Snap Android Window Left ½") {
                viewModel.snapAndroidWindow(.left)
            }

            railIcon("rectangle.righthalf.filled", help: "Snap Android Window Right ½") {
                viewModel.snapAndroidWindow(.right)
            }

            railIcon("arrow.up.left.and.arrow.down.right", help: "Maximize Android Window") {
                viewModel.snapAndroidWindow(.maximize)
            }

            railIcon("iphone.and.arrow.forward", help: "Pull Phone App to DeX") {
                viewModel.pullPhoneAppToDex()
            }

            Spacer(minLength: 4)

            Divider().overlay(DexTheme.border).frame(width: 24)

            railIcon("stop.fill", tint: DexTheme.coral, help: "Stop DeX Session") {
                viewModel.stopSession()
            }
        }
        .padding(.vertical, 10)
        .frame(width: 54)
    }

    private var expandedDrawer: some View {
        VStack(spacing: 0) {
            HStack {
                Label("DeX Sidebar", systemImage: "sidebar.left")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DexTheme.cyan)
                Spacer()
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
            .padding(.bottom, 4)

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
                .frame(width: 34, height: 30)
                .background(
                    isActive ? DexTheme.cyan.opacity(0.18) : DexTheme.surfaceElevated.opacity(0.7),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isActive ? DexTheme.cyan.opacity(0.55) : DexTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
