import AppKit
import SwiftUI

@MainActor
final class ScreenshotOverlayController {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(image: NSImage, fileURL: URL) {
        dismissTask?.cancel()
        panel?.close()

        let contentView = ScreenshotToastView(
            image: image,
            fileURL: fileURL,
            onOpen: { [weak self] in
                NSWorkspace.shared.open(fileURL)
                self?.dismiss()
            },
            onReveal: { [weak self] in
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                self?.dismiss()
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            },
            onHoverChanged: { [weak self] hovering in
                if hovering {
                    self?.dismissTask?.cancel()
                } else {
                    self?.scheduleDismiss()
                }
            }
        )

        let hosting = NSHostingView(rootView: contentView)
        let size = NSSize(width: 240, height: 175)
        hosting.frame = NSRect(origin: .zero, size: size)

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.maxX - size.width - 20,
                y: visible.minY + 20
            )
            panel.setFrameOrigin(origin)
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        self.panel = panel
        scheduleDismiss()
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        guard let currentPanel = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            currentPanel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                currentPanel.close()
            }
        })
    }

    private func scheduleDismiss() {
        dismissTask?.cancel()
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}

private struct ScreenshotToastView: View {
    let image: NSImage
    let fileURL: URL
    let onOpen: () -> Void
    let onReveal: () -> Void
    let onDismiss: () -> Void
    let onHoverChanged: (Bool) -> Void

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 220, maxHeight: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTapGesture { onOpen() }
                    .onDrag {
                        NSItemProvider(object: fileURL as NSURL)
                    }

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.white, .black.opacity(0.65))
                }
                .buttonStyle(.plain)
                .padding(4)
            }

            HStack(spacing: 8) {
                Text("Saved to Downloads")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("Finder") {
                    onReveal()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .padding(10)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        )
        .onHover { hovering in
            onHoverChanged(hovering)
        }
    }
}
