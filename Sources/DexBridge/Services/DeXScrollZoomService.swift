import AppKit
import Carbon
import CoreGraphics
import Foundation

/// Translates `Control + Scroll Wheel` inside the frontmost `scrcpy` DeX window
/// into `Ctrl + =` (zoom in) / `Ctrl + -` (zoom out) key events sent directly to `scrcpy`,
/// enabling scroll-wheel zoom in Samsung Notes, browsers, and docs while keeping the
/// normal free macOS cursor (`--mouse=sdk`).
final class DeXScrollZoomService: @unchecked Sendable {
    private let lock = NSLock()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var targetPID: Int32 = 0
    private var lastZoomTime: TimeInterval = 0

    /// Starts intercepting `Control + Scroll` while `pid` is frontmost.
    /// Returns `false` if macOS Accessibility permission is not granted yet.
    @discardableResult
    func start(forPID pid: Int32) -> Bool {
        stop()
        lock.lock()
        targetPID = pid
        lastZoomTime = 0
        lock.unlock()

        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userData -> Unmanaged<CGEvent>? in
                guard let userData else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<DeXScrollZoomService>.fromOpaque(userData).takeUnretainedValue()
                return service.handleEvent(type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        lock.lock()
        eventTap = tap
        runLoopSource = source
        lock.unlock()
        return true
    }

    func stop() {
        lock.lock()
        let tap = eventTap
        let source = runLoopSource
        eventTap = nil
        runLoopSource = nil
        targetPID = 0
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            lock.unlock()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }

        lock.lock()
        let pid = targetPID
        lock.unlock()
        guard pid > 0 else { return Unmanaged.passUnretained(event) }

        let flags = event.flags
        guard flags.contains(.maskControl),
              !flags.contains(.maskCommand),
              !flags.contains(.maskAlternate) else {
            return Unmanaged.passUnretained(event)
        }

        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard frontPID == pid else { return Unmanaged.passUnretained(event) }

        let deltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let lineDelta = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let dir = deltaY != 0 ? deltaY : Double(lineDelta)
        guard abs(dir) >= 0.5 else { return nil }

        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let elapsed = now - lastZoomTime
        if elapsed < 0.12 {
            lock.unlock()
            return nil
        }
        lastZoomTime = now
        lock.unlock()

        // Use layout-independent Numpad +/- (works on French AZERTY, QWERTY, etc.).
        // Scroll up (positive) = Zoom In (Ctrl + Numpad '+'); scroll down = Zoom Out (Ctrl + Numpad '-').
        let keyCode: CGKeyCode = dir > 0 ? CGKeyCode(kVK_ANSI_KeypadPlus) : CGKeyCode(kVK_ANSI_KeypadMinus)
        postCtrlKey(keyCode: keyCode, toPID: pid)
        return nil
    }

    private func postCtrlKey(keyCode: CGKeyCode, toPID pid: Int32) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = .maskControl
        up.flags = .maskControl
        down.postToPid(pid)
        up.postToPid(pid)
    }
}
