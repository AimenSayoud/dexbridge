@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics
import Foundation

enum TrackpadInjectorService {
    static func handle(action: String, dx: Double, dy: Double, scrollY: Double, scrollX: Double = 0) {
        let currentLoc = CGEvent(source: nil)?.location ?? .zero

        switch action {
        case "MOVE":
            let next = clampedCursorPoint(CGPoint(x: currentLoc.x + dx, y: currentLoc.y + dy))
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: next, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        case "LEFT_DOWN":
            let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: currentLoc, mouseButton: .left)
            down?.post(tap: .cghidEventTap)
        case "DRAG":
            let next = clampedCursorPoint(CGPoint(x: currentLoc.x + dx, y: currentLoc.y + dy))
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: next, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        case "LEFT_UP":
            let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: currentLoc, mouseButton: .left)
            up?.post(tap: .cghidEventTap)
        case "LEFT_CLICK":
            postClick(button: .left, at: currentLoc, clickCount: 1)
        case "DOUBLE_CLICK":
            postClick(button: .left, at: currentLoc, clickCount: 2)
        case "RIGHT_CLICK":
            postClick(button: .right, at: currentLoc, clickCount: 1)
        case "SCROLL":
            let dyInt = Int32(scrollY.rounded())
            let dxInt = Int32(scrollX.rounded())
            if dyInt != 0 || dxInt != 0 {
                CGEvent(
                    scrollWheelEvent2Source: nil,
                    units: .pixel,
                    wheelCount: 2,
                    wheel1: dyInt,
                    wheel2: dxInt,
                    wheel3: 0
                )?.post(tap: .cghidEventTap)
            }
        default:
            break
        }
    }

    static func handleKeyboard(text: String?, key: String?) {
        if let text, !text.isEmpty {
            typeUnicodeText(text)
            return
        }
        guard let key else { return }
        switch key {
        case "ENTER": postKey(36)
        case "BACKSPACE": postKey(51)
        case "TAB": postKey(48)
        case "ESCAPE": postKey(53)
        case "UP": postKey(126)
        case "DOWN": postKey(125)
        case "LEFT": postKey(123)
        case "RIGHT": postKey(124)
        case "CMD_C": postKey(8, flags: .maskCommand)
        case "CMD_V": postKey(9, flags: .maskCommand)
        case "CMD_Z": postKey(6, flags: .maskCommand)
        case "SPOTLIGHT": postKey(49, flags: .maskCommand)
        default: break
        }
    }

    static func handleWindowOrSpace(command: String) {
        switch command {
        case "SPACE_LEFT":
            postKey(123, flags: .maskControl)
        case "SPACE_RIGHT":
            postKey(124, flags: .maskControl)
        case "MISSION_CONTROL":
            postKey(126, flags: .maskControl)
        case "WINDOW_SNAP_LEFT":
            snapFrontmostWindow(mode: .left)
        case "WINDOW_SNAP_RIGHT":
            snapFrontmostWindow(mode: .right)
        case "WINDOW_MAXIMIZE":
            snapFrontmostWindow(mode: .maximize)
        case "WINDOW_CENTER":
            snapFrontmostWindow(mode: .center)
        default:
            break
        }
    }

    private enum SnapMode { case left, right, maximize, center }

    private static func snapFrontmostWindow(mode: SnapMode) {
        DispatchQueue.main.async {
            guard AXIsProcessTrusted(),
                  let app = NSWorkspace.shared.frontmostApplication else {
                return
            }
            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            var focusedWindowRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowRef) == .success,
                  let windowRef = focusedWindowRef else {
                return
            }
            let window = windowRef as! AXUIElement

            let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
            let screen = NSScreen.main ?? NSScreen.screens.first
            guard let visible = screen?.visibleFrame else { return }

            // Convert Cocoa bottom-left visibleFrame to Quartz top-left coordinates
            let quartzTop = primaryHeight - (visible.origin.y + visible.height)
            let targetFrame: CGRect
            switch mode {
            case .left:
                targetFrame = CGRect(x: visible.origin.x, y: quartzTop, width: floor(visible.width / 2), height: visible.height)
            case .right:
                let half = floor(visible.width / 2)
                targetFrame = CGRect(x: visible.origin.x + half, y: quartzTop, width: visible.width - half, height: visible.height)
            case .maximize:
                targetFrame = CGRect(x: visible.origin.x, y: quartzTop, width: visible.width, height: visible.height)
            case .center:
                let w = floor(visible.width * 0.72)
                let h = floor(visible.height * 0.78)
                targetFrame = CGRect(
                    x: visible.origin.x + floor((visible.width - w) / 2),
                    y: quartzTop + floor((visible.height - h) / 2),
                    width: w,
                    height: h
                )
            }

            var origin = targetFrame.origin
            var size = targetFrame.size
            if let posVal = AXValueCreate(.cgPoint, &origin),
               let sizeVal = AXValueCreate(.cgSize, &size) {
                AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal)
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal)
            }
        }
    }

    private static func typeUnicodeText(_ text: String) {
        let utf16 = Array(text.utf16)
        let chunkSize = 16
        var offset = 0
        while offset < utf16.count {
            let end = min(offset + chunkSize, utf16.count)
            var slice = Array(utf16[offset..<end])
            if let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
                down.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                up.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
            offset = end
        }
    }

    private static func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) {
        let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func clampedCursorPoint(_ point: CGPoint) -> CGPoint {
        var displayCount: UInt32 = 0
        var activeDisplays = [CGDirectDisplayID](repeating: 0, count: 8)
        guard CGGetActiveDisplayList(8, &activeDisplays, &displayCount) == .success, displayCount > 0 else {
            return point
        }
        let boundsList = (0..<Int(displayCount)).map { CGDisplayBounds(activeDisplays[$0]) }
        if boundsList.contains(where: { $0.contains(point) }) {
            return point
        }
        // Clamp to the nearest display bounds
        let nearest = boundsList.min { a, b in
            let da = hypot(point.x - a.midX, point.y - a.midY)
            let db = hypot(point.x - b.midX, point.y - b.midY)
            return da < db
        } ?? boundsList[0]
        return CGPoint(
            x: min(max(point.x, nearest.minX), nearest.maxX - 1),
            y: min(max(point.y, nearest.minY), nearest.maxY - 1)
        )
    }

    private static func postClick(button: CGMouseButton, at point: CGPoint, clickCount: Int64) {
        let downType: CGEventType = (button == .left) ? .leftMouseDown : .rightMouseDown
        let upType: CGEventType = (button == .left) ? .leftMouseUp : .rightMouseUp
        let down = CGEvent(mouseEventSource: nil, mouseType: downType, mouseCursorPosition: point, mouseButton: button)
        let up = CGEvent(mouseEventSource: nil, mouseType: upType, mouseCursorPosition: point, mouseButton: button)
        down?.setIntegerValueField(.mouseEventClickState, value: clickCount)
        up?.setIntegerValueField(.mouseEventClickState, value: clickCount)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
