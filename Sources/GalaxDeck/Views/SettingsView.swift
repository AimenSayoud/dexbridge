import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: BridgeViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DexCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        DexSectionHeader(title: "Android QR Pairing", icon: "qrcode")
                        if let name = viewModel.companionDeviceName {
                            let via = viewModel.companionTransport?.rawValue ?? "Wi-Fi"
                            Label("\(name) · \(via)", systemImage: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(viewModel.companionTransport == .tunnel ? DexTheme.cyan : DexTheme.emerald)
                                .lineLimit(1)
                        } else {
                            Text("Port 47892")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }

                    if let qr = viewModel.pairingQRImage {
                        HStack(spacing: 12) {
                            Image(nsImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 104, height: 104)
                                .padding(5)
                                .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 6) {
                                Text(viewModel.companionDeviceName != nil ? "Paired" : "Scan to Pair")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                if let wss = viewModel.remoteTunnelURL {
                                    Text("Online WSS included in QR")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(DexTheme.cyan)
                                    Button("Copy WSS") { viewModel.copyRemoteTunnelURL() }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                        .help(wss)
                                }
                                HStack(spacing: 6) {
                                    Button("Refresh") { viewModel.refreshPairingQR() }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)

                                    Button("Copy URI") { viewModel.copyPairingURIToClipboard() }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)

                                    Button("New Token") { viewModel.regeneratePairingQR() }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                }
                            }
                        }
                    } else {
                        Text("Enable Wi-Fi or Remote Link for QR")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }

            DexCard {
                VStack(alignment: .leading, spacing: 8) {
                    DexSectionHeader(title: "Automation", icon: "gearshape.2")

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                        DexToggleChip(title: "Auto-Reconnect", icon: "arrow.triangle.2.circlepath", isOn: $viewModel.config.autoReconnect)
                        DexToggleChip(
                            title: "Hotspot Auto",
                            icon: "wifi.circle",
                            isOn: Binding(
                                get: { viewModel.config.autoConnectOnHotspot },
                                set: { viewModel.setAutoConnectOnHotspot($0) }
                            )
                        )
                        DexToggleChip(
                            title: "At Login",
                            icon: "power.circle",
                            isOn: Binding(
                                get: { viewModel.config.launchAtLogin },
                                set: { viewModel.setLaunchAtLogin($0) }
                            )
                        )
                        DexToggleChip(title: "Notifications", icon: "bell.badge", isOn: $viewModel.config.mirrorNotifications)
                        DexToggleChip(title: "Auto 2FA", icon: "key.viewfinder", isOn: $viewModel.config.autoCopyOTP)
                        DexToggleChip(title: "Thermal Guard", icon: "thermometer.medium", isOn: $viewModel.config.autoThermalGuard)
                        DexToggleChip(title: "Bitrate Guard", icon: "speedometer", isOn: $viewModel.config.autoBitrateGuard)
                        DexToggleChip(title: "Pause Media", icon: "pause.circle", isOn: $viewModel.config.autoPauseMacMedia)
                        DexToggleChip(title: "DeX Sidebar", icon: "sidebar.left", isOn: $viewModel.config.showDockedSidebar)
                        DexToggleChip(title: "MCP Server", icon: "cpu", isOn: $viewModel.config.enableMCPServer)
                        DexToggleChip(title: "Finder WebDAV", icon: "externaldrive", isOn: $viewModel.config.enableWebDAVMount)
                        DexToggleChip(title: "Auto Profile", icon: "wand.and.stars", isOn: $viewModel.config.autoTransportProfile)
                        DexToggleChip(title: "Auto-Fit DeX", icon: "viewfinder", isOn: $viewModel.config.autoFitDexWindows)
                        DexToggleChip(title: "Auto Clip", icon: "doc.on.clipboard", isOn: $viewModel.config.autoClipboardSync)
                        DexToggleChip(title: "Image Clip", icon: "photo.on.rectangle", isOn: $viewModel.config.imageClipboardSync)
                        DexToggleChip(
                            title: "Drop Folder",
                            icon: "tray.and.arrow.up",
                            isOn: Binding(
                                get: { viewModel.config.dropFolderSync },
                                set: { viewModel.setDropFolderSync($0) }
                            )
                        )
                        DexToggleChip(
                            title: "Remote Link",
                            icon: "globe",
                            isOn: Binding(
                                get: { viewModel.isRemoteTunnelActive },
                                set: { _ in viewModel.toggleRemoteTunnel() }
                            )
                        )
                    }

                    HStack(spacing: 6) {
                        hotkeyChip("⌘⇧D", "DeX")
                        hotkeyChip("⌘⇧S", "Snap")
                        hotkeyChip("⌘⇧P", "Shield")
                        hotkeyChip("⌘⇧L", "Lock")
                    }
                    .padding(.top, 2)
                }
            }

            DexCard {
                VStack(alignment: .leading, spacing: 8) {
                    DexSectionHeader(title: "Network & Binaries", icon: "network")

                    HStack(spacing: 8) {
                        TextField("Hotspot IP (auto: \(viewModel.detectedGatewayIP ?? "192.168.43.1"))", text: $viewModel.config.manualIP)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        TextField("Port", value: $viewModel.config.port, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                            .frame(width: 60)
                    }

                    TextField("Tailscale / Mesh IP (optional: 100.x.x.x)", text: $viewModel.config.tailscaleIP)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)

                    binaryStatusRow(
                        name: "adb",
                        resolved: viewModel.resolvedAdbPath,
                        customPath: $viewModel.config.customAdbPath
                    )
                    binaryStatusRow(
                        name: "scrcpy",
                        resolved: viewModel.resolvedScrcpyPath,
                        customPath: $viewModel.config.customScrcpyPath
                    )

                    if viewModel.config.enableMCPServer {
                        HStack {
                            Label("MCP Auth Token (:47894)", systemImage: "key.fill")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Button("Copy Token") {
                                viewModel.copyMCPToken()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        .padding(.top, 2)
                    }

                    if viewModel.config.enableWebDAVMount {
                        HStack {
                            Label("Finder WebDAV Pass (user: galaxdeck)", systemImage: "externaldrive.badge.checkmark")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Button("Copy Pass") {
                                viewModel.copyWebDAVPassword()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        .padding(.top, 2)
                    }

                    HStack {
                        Label("Reset Stream & DeX Defaults", systemImage: "arrow.counterclockwise")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        Button("Reset to Optimal") {
                            viewModel.applyOneUI8OptimalPreset()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.top, 2)

                    HStack {
                        Label(
                            viewModel.finderQuickActionInstalled ? "Finder Quick Action Ready" : "Finder Quick Action",
                            systemImage: viewModel.finderQuickActionInstalled ? "checkmark.circle.fill" : "bolt.square"
                        )
                        .font(.caption)
                        .foregroundStyle(viewModel.finderQuickActionInstalled ? DexTheme.emerald : .white.opacity(0.8))
                        Spacer()
                        Button(viewModel.finderQuickActionInstalled ? "Reinstall" : "Install") {
                            viewModel.installFinderQuickAction()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func binaryStatusRow(name: String, resolved: String?, customPath: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Image(systemName: resolved != nil ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(resolved != nil ? DexTheme.emerald : DexTheme.amber)
                .font(.caption)
            Text(name)
                .font(.caption.weight(.medium))
                .frame(width: 44, alignment: .leading)
            TextField(resolved ?? "Custom path to \(name)", text: customPath)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.caption2)
        }
    }

    private func hotkeyChip(_ keys: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(DexTheme.cyan)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(DexTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().stroke(DexTheme.borderSubtle, lineWidth: 1))
    }
}
