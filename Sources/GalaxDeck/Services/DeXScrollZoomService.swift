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
    private var isTargetFrontmost: Bool = false
    private var workspaceObserver: NSObjectProtocol?
    private var lastZoomTime: TimeInterval = 0
    var onZoom: (@Sendable (Bool) -> Void)?

    /// Starts intercepting `Control + Scroll` while `pid` is frontmost.
    /// Returns `false` if macOS Accessibility permission is not granted yet.
    @discardableResult
    func start(forPID pid: Int32) -> Bool {
        stop()
        let initialFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        lock.lock()
        targetPID = pid
        isTargetFrontmost = initialFrontmost
        lastZoomTime = 0
        lock.unlock()

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let active = (app?.processIdentifier == pid)
            self.lock.lock()
            self.isTargetFrontmost = active
            self.lock.unlock()
        }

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
        if let obs = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            workspaceObserver = nil
        }
        lock.lock()
        let tap = eventTap
        let source = runLoopSource
        eventTap = nil
        runLoopSource = nil
        targetPID = 0
        isTargetFrontmost = false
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

        lock.lock()
        let frontmost = isTargetFrontmost
        lock.unlock()
        guard frontmost else { return Unmanaged.passUnretained(event) }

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

        // Scroll up (positive) = Zoom In; scroll down = Zoom Out.
        // Post Ctrl+= / Ctrl+- directly to scrcpy's PID (0ms latency, no ADB subprocess,
        // no randomized displayID dependency, and no duplicate ADB Ctrl hold).
        Self.postZoomShortcut(zoomIn: dir > 0, toPID: pid)
        onZoom?(dir > 0)
        return nil
    }

    private static func postZoomShortcut(zoomIn: Bool, toPID pid: Int32) {
        let keyCode = CGKeyCode(zoomIn ? kVK_ANSI_Equal : kVK_ANSI_Minus)
        let source = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) {
            down.flags = .maskControl
            down.postToPid(pid)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            up.flags = .maskControl
            up.postToPid(pid)
        }
    }
}
