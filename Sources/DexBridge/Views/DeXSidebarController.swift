import AppKit
import SwiftUI

enum SidebarDisplayMode {
    case floatingOrb
    case collapsedRail
    case expandedDrawer
}

@MainActor
final class DeXSidebarController {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<DeXSidebarView>?
    private weak var viewModel: BridgeViewModel?
    private var mode: SidebarDisplayMode = .collapsedRail
    private var customOrbOrigin: NSPoint?
    private var lastDexFrame: NSRect?

    func attach(to viewModel: BridgeViewModel) {
        self.viewModel = viewModel
        ensurePanel()
    }

    func update(dexWindow: TrackedWindowFrame?, dexPID: Int32, hiddenByPrivacy: Bool) {
        guard let dexWindow, dexWindow.isOnScreen, !hiddenByPrivacy else {
            panel?.orderOut(nil)
            return
        }

        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let isDexOrBridgeActive = (frontPID == dexPID) || NSApp.isActive || dexWindow.isFullscreen
        guard isDexOrBridgeActive else {
            panel?.orderOut(nil)
            return
        }

        ensurePanel()
        lastDexFrame = dexWindow.cocoaFrame
        positionPanel(relativeTo: dexWindow.cocoaFrame, animated: false)
        if panel?.isVisible == false {
            panel?.orderFrontRegardless()
        }
    }

    func hide() {
        panel?.orderOut(nil)
        lastDexFrame = nil
    }

    func close() {
        panel?.close()
        panel = nil
        hostingView = nil
        lastDexFrame = nil
        mode = .collapsedRail
    }

    private func ensurePanel() {
        guard panel == nil, let viewModel else { return }

        let root = makeRootView(viewModel: viewModel)
        let hosting = NSHostingView(rootView: root)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 52, height: 420),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovable = true
        p.isMovableByWindowBackground = (mode == .floatingOrb)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = hosting

        self.panel = p
        self.hostingView = hosting
    }

    private func setMode(_ newMode: SidebarDisplayMode) {
        if mode == .floatingOrb, let currentOrigin = panel?.frame.origin {
            customOrbOrigin = currentOrigin
        }
        mode = newMode
        panel?.isMovableByWindowBackground = (newMode == .floatingOrb)
        guard let viewModel, let hostingView else { return }
        hostingView.rootView = makeRootView(viewModel: viewModel)
        if let dexFrame = lastDexFrame {
            positionPanel(relativeTo: dexFrame, animated: true)
        }
    }

    private func makeRootView(viewModel: BridgeViewModel) -> DeXSidebarView {
        DeXSidebarView(
            viewModel: viewModel,
            mode: mode,
            onSetMode: { [weak self] newMode in
                self?.setMode(newMode)
            }
        )
    }

    private func positionPanel(relativeTo dexFrame: NSRect, animated: Bool) {
        guard let panel else { return }

        if mode == .floatingOrb {
            let orbSize: CGFloat = 46
            let screen = NSScreen.screens.first(where: { $0.frame.intersects(dexFrame) }) ?? NSScreen.main ?? NSScreen.screens.first
            let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
            let origin = customOrbOrigin ?? NSPoint(
                x: max(visible.minX + 14, dexFrame.minX + 14),
                y: min(max(dexFrame.midY - orbSize / 2, visible.minY + 14), visible.maxY - orbSize - 14)
            )
            if customOrbOrigin == nil || animated {
                let target = NSRect(origin: origin, size: NSSize(width: orbSize, height: orbSize))
                if animated {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.16
                        panel.animator().setFrame(target, display: true)
                    }
                } else {
                    panel.setFrame(target, display: true)
                }
            }
            return
        }

        let width: CGFloat = (mode == .expandedDrawer) ? 400 : 52
        let maxPanelHeight: CGFloat = (mode == .expandedDrawer) ? min(640, max(440, dexFrame.height - 16)) : min(460, max(380, dexFrame.height - 24))

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(dexFrame) }) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        // Dock outside DeX's left edge if room exists; otherwise float neatly inside the left edge
        let outsideX = dexFrame.minX - width - 8
        let x: CGFloat
        if outsideX >= visible.minX {
            x = outsideX
        } else {
            x = max(visible.minX + 8, dexFrame.minX + 8)
        }

        let centeredY = dexFrame.midY - (maxPanelHeight / 2)
        let clampedY = min(max(centeredY, visible.minY + 8), visible.maxY - maxPanelHeight - 8)
        let targetFrame = NSRect(x: x, y: clampedY, width: width, height: maxPanelHeight)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }
}
