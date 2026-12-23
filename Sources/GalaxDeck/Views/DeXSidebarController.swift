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
    private var lastIsFullscreen = false

    private var dragStartOrigin: NSPoint?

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
        let frameChanged = (lastDexFrame != dexWindow.cocoaFrame) || (lastIsFullscreen != dexWindow.isFullscreen)
        if frameChanged {
            lastDexFrame = dexWindow.cocoaFrame
            lastIsFullscreen = dexWindow.isFullscreen
            positionPanel(relativeTo: dexWindow.cocoaFrame, isFullscreen: dexWindow.isFullscreen, animated: false)
        }
        if panel?.isVisible == false {
            if !frameChanged {
                positionPanel(relativeTo: dexWindow.cocoaFrame, isFullscreen: dexWindow.isFullscreen, animated: false)
            }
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
        customOrbOrigin = nil
        mode = .collapsedRail
    }

    private func ensurePanel() {
        guard panel == nil, let viewModel else { return }

        let root = makeRootView(viewModel: viewModel)
        let hosting = NSHostingView(rootView: root)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 58, height: 480),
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
            positionPanel(relativeTo: dexFrame, isFullscreen: lastIsFullscreen, animated: true)
        }
    }

    private func makeRootView(viewModel: BridgeViewModel) -> DeXSidebarView {
        return DeXSidebarView(
            viewModel: viewModel,
            mode: mode,
            onSetMode: { [weak self] newMode in
                self?.setMode(newMode)
            },
            onDragPill: { [weak self] delta, ended in
                self?.dragFloatingPill(delta: delta, ended: ended)
            }
        )
    }

    private func dragFloatingPill(delta: CGSize, ended: Bool) {
        guard mode == .floatingOrb, let panel else { return }
        if dragStartOrigin == nil {
            dragStartOrigin = panel.frame.origin
        }
        guard let start = dragStartOrigin else { return }
        // SwiftUI DragGesture y increases downward; AppKit screen y increases upward.
        let next = NSPoint(x: start.x + delta.width, y: start.y - delta.height)
        panel.setFrameOrigin(next)
        customOrbOrigin = next
        if ended {
            dragStartOrigin = nil
        }
    }

    private func positionPanel(relativeTo dexFrame: NSRect, isFullscreen: Bool, animated: Bool) {
        guard let panel else { return }

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(dexFrame) }) ?? NSScreen.main ?? NSScreen.screens.first
        let bounds = isFullscreen
            ? (screen?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800))
            : (screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800))

        if mode == .floatingOrb {
            let pillSize = NSSize(width: 96, height: 34)
            let defaultOrigin = NSPoint(
                x: max(bounds.minX + 10, dexFrame.minX + 10),
                y: min(max(dexFrame.midY - pillSize.height / 2, bounds.minY + 14), bounds.maxY - pillSize.height - 14)
            )
            let rawOrigin = customOrbOrigin ?? defaultOrigin
            let clampedOrigin = NSPoint(
                x: min(max(rawOrigin.x, bounds.minX + 6), bounds.maxX - pillSize.width - 6),
                y: min(max(rawOrigin.y, bounds.minY + 6), bounds.maxY - pillSize.height - 6)
            )
            if customOrbOrigin == nil || animated {
                let target = NSRect(origin: clampedOrigin, size: pillSize)
                if animated {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.18
                        panel.animator().setFrame(target, display: true)
                    }
                } else {
                    panel.setFrame(target, display: true)
                }
            }
            return
        }

        let width: CGFloat = (mode == .expandedDrawer) ? 404 : 64
        let idealHeight: CGFloat = (mode == .expandedDrawer) ? 640 : 472
        let maxPanelHeight: CGFloat = min(idealHeight, max(360, dexFrame.height - 20))

        // Dock outside DeX's left edge if room exists; otherwise float neatly inside the left edge.
        let outsideX = dexFrame.minX - width - 8
        let x = (outsideX >= bounds.minX) ? outsideX : max(bounds.minX + 8, dexFrame.minX + 8)

        let centeredY = dexFrame.midY - (maxPanelHeight / 2)
        let clampedY = min(max(centeredY, bounds.minY + 8), bounds.maxY - maxPanelHeight - 8)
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
