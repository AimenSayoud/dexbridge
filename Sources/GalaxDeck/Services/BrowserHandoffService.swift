import AppKit
import Foundation

/// Reads the active tab URL from the frontmost or running Mac browser (Safari, Chrome, Arc, Brave)
/// without spawning AppleScript for browsers that aren't running.
enum BrowserHandoffService {
    private static let candidates: [(bundleID: String, script: String)] = [
        ("com.apple.Safari", #"tell application "Safari" to if (count of windows) > 0 then return URL of front document"#),
        ("com.google.Chrome", #"tell application "Google Chrome" to if (count of windows) > 0 then return URL of active tab of front window"#),
        ("company.thebrowser.Browser", #"tell application "Arc" to if (count of windows) > 0 then return URL of active tab of front window"#),
        ("com.brave.Browser", #"tell application "Brave Browser" to if (count of windows) > 0 then return URL of active tab of front window"#)
    ]

    static func activeBrowserURL() async -> String? {
        let runningIDs = await MainActor.run {
            Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        }

        for candidate in candidates where runningIDs.contains(candidate.bundleID) {
            guard let res = try? await ProcessRunner.run(
                executable: "/usr/bin/osascript",
                arguments: ["-e", candidate.script]
            ), res.exitCode == 0 else {
                continue
            }
            let url = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if url.hasPrefix("http://") || url.hasPrefix("https://") {
                return url
            }
        }
        return nil
    }
}
