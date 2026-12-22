import AppKit
import Foundation

struct TrackedWindowFrame: Equatable, Sendable {
    let cocoaFrame: NSRect
    let isOnScreen: Bool
    let isFullscreen: Bool
}

enum WindowTrackerService {
    static func mainWindowFrame(forPID pid: Int32) -> TrackedWindowFrame? {
        guard let primaryHeight = NSScreen.screens.first?.frame.height,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        var bestBounds: CGRect?
        var bestArea: Double = 0
        var bestOnScreen = false

        for info in list {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? Int32,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? Double,
                  let y = bounds["Y"] as? Double,
                  let w = bounds["Width"] as? Double,
                  let h = bounds["Height"] as? Double,
                  w >= 200, h >= 200 else {
                continue
            }

            let isOnScreen = (info[kCGWindowIsOnscreen as String] as? Bool) ?? true
            let name = (info[kCGWindowName as String] as? String) ?? ""
            let rect = CGRect(x: x, y: y, width: w, height: h)

            if name.contains("Samsung DeX") || name.contains("Samsung Galaxy") {
                bestBounds = rect
                bestOnScreen = isOnScreen
                break
            }

            let area = w * h
            if area > bestArea {
                bestArea = area
                bestBounds = rect
                bestOnScreen = isOnScreen
            }
        }

        guard let quartzRect = bestBounds else { return nil }
        // Convert Quartz top-left origin to Cocoa bottom-left origin
        let cocoaY = primaryHeight - (quartzRect.origin.y + quartzRect.height)
        let cocoaRect = NSRect(x: quartzRect.origin.x, y: cocoaY, width: quartzRect.width, height: quartzRect.height)
        let targetScreen = NSScreen.screens.first(where: { $0.frame.intersects(cocoaRect) })
        let isFullscreen = targetScreen.map {
            cocoaRect.width >= $0.frame.width - 2 && cocoaRect.height >= $0.frame.height - 2
        } ?? false
        return TrackedWindowFrame(cocoaFrame: cocoaRect, isOnScreen: bestOnScreen, isFullscreen: isFullscreen)
    }
}
