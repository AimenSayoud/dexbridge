import Foundation

struct RemoteFileItem: Identifiable, Hashable, Sendable {
    var id: String { fullPath }
    let name: String
    let fullPath: String
    let isDirectory: Bool
    let sizeBytes: Int64?

    var formattedSize: String {
        guard !isDirectory, let sizeBytes else { return "Folder" }
        return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum AndroidWindowSnap: String, Sendable {
    case left
    case right
    case maximize
    case center
}

struct AndroidDisplayTasks: Sendable {
    let dexDisplayID: Int?
    let dexTopTaskID: Int?
    let phoneTopTaskID: Int?
    let dexRunningApps: [RunningDexApp]
}

struct RunningDexApp: Identifiable, Equatable, Sendable {
    let taskID: Int
    let packageName: String
    let displayName: String
    let isVisible: Bool

    var id: Int { taskID }

    var shortBadge: String {
        let words = displayName.split(separator: " ")
        if words.count >= 2 {
            return String(words[0].prefix(1) + words[1].prefix(1)).uppercased()
        }
        return String(displayName.prefix(2)).uppercased()
    }

    var symbolName: String? {
        let pkg = packageName.lowercased()
        if pkg.contains("notes") { return "note.text" }
        if pkg.contains("chrome") || pkg.contains("sbrowser") || pkg.contains("browser") { return "globe" }
        if pkg.contains("gallery") { return "photo" }
        if pkg.contains("myfiles") || pkg.contains("documentsui") { return "folder.fill" }
        if pkg.contains("settings") { return "gearshape.fill" }
        if pkg.contains("messaging") || pkg.contains("mms") || pkg.contains("telegram") || pkg.contains("whatsapp") { return "message.fill" }
        if pkg.contains("youtube") || pkg.contains("music") || pkg.contains("spotify") { return "play.rectangle.fill" }
        if pkg.contains("calendar") { return "calendar" }
        if pkg.contains("camera") { return "camera.fill" }
        if pkg.contains("dialer") || pkg.contains("incallui") { return "phone.fill" }
        if pkg.contains("gm") || pkg.contains("mail") { return "envelope.fill" }
        return nil
    }
}

struct ADBService: Sendable {
    func adbPath(customPath: String) -> String? {
        BinaryResolver.resolve(name: "adb", customPath: customPath)
    }

    func detectHotspotGatewayIP() async -> String? {
        for iface in ["en0", "en1", "en2"] {
            if let result = try? await ProcessRunner.run(
                executable: "/usr/sbin/ipconfig",
                arguments: ["getoption", iface, "router"]
            ), result.exitCode == 0 {
                let ip = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                if isValidIPv4(ip) {
                    return ip
                }
            }
        }
        return nil
    }

    func listDevices(adbBinary: String) async throws -> [ADBDevice] {
        let result = try await ProcessRunner.run(executable: adbBinary, arguments: ["devices", "-l"])
        return parseDevices(result.output)
    }

    func connect(adbBinary: String, ip: String, port: Int) async throws -> CommandResult {
        try await ProcessRunner.run(executable: adbBinary, arguments: ["connect", "\(ip):\(port)"])
    }

    func disconnect(adbBinary: String, serial: String) async {
        _ = try? await ProcessRunner.run(executable: adbBinary, arguments: ["disconnect", serial])
    }

    func enableTCPIP(adbBinary: String, port: Int) async throws -> CommandResult {
        try await ProcessRunner.run(executable: adbBinary, arguments: ["tcpip", "\(port)"])
    }

    /// `adb -s <serial> tcpip <port>` — targets one device so stale wireless entries don't
    /// cause "more than one device/emulator".
    func enableTCPIP(adbBinary: String, serial: String, port: Int) async throws -> CommandResult {
        try await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "tcpip", "\(port)"])
    }

    /// IPv4 addresses on the phone, keyed by interface (wlan0, swlan0 = Samsung hotspot, ap0...).
    func phoneIPv4Addresses(adbBinary: String, serial: String) async -> [(iface: String, ip: String)] {
        guard let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "ip", "-o", "-4", "addr", "show"]
        ), res.exitCode == 0 else {
            return []
        }
        // Line format: "23: swlan0    inet 192.0.2.10/24 brd ... scope global swlan0"
        var out: [(iface: String, ip: String)] = []
        for line in res.output.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let inetIdx = parts.firstIndex(of: "inet"), inetIdx + 1 < parts.count, parts.count > 1 else { continue }
            let iface = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            let ip = String(parts[inetIdx + 1].split(separator: "/").first ?? "")
            guard isValidIPv4(ip), !ip.hasPrefix("127."), iface != "lo" else { continue }
            out.append((iface, ip))
        }
        return out
    }

    /// Quick TCP probe (no adb involved) to see whether something listens on ip:port.
    func isPortOpen(ip: String, port: Int, timeoutSeconds: Int = 2) async -> Bool {
        guard let res = try? await ProcessRunner.run(
            executable: "/usr/bin/nc",
            arguments: ["-z", "-G", "\(timeoutSeconds)", ip, "\(port)"]
        ) else {
            return false
        }
        return res.exitCode == 0
    }

    func fetchBatteryTelemetry(adbBinary: String, serial: String) async -> PhoneTelemetry? {
        guard let result = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "dumpsys", "battery"]
        ), result.exitCode == 0 else {
            return nil
        }

        var level: Int?
        var status: Int?
        var tempTenths: Int?

        for line in result.output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("level:"),
               let val = Int(trimmed.dropFirst("level:".count).trimmingCharacters(in: .whitespaces)) {
                level = val
            } else if trimmed.hasPrefix("status:"),
                      let val = Int(trimmed.dropFirst("status:".count).trimmingCharacters(in: .whitespaces)) {
                status = val
            } else if trimmed.hasPrefix("temperature:"),
                      let val = Int(trimmed.dropFirst("temperature:".count).trimmingCharacters(in: .whitespaces)) {
                tempTenths = val
            }
        }

        guard let batteryLevel = level else { return nil }
        // Android BatteryManager: 2 = CHARGING, 5 = FULL
        let isCharging = (status == 2 || status == 5)
        let tempC = tempTenths.map { Double($0) / 10.0 }
        return PhoneTelemetry(batteryLevel: batteryLevel, isCharging: isCharging, temperatureC: tempC)
    }

    func pushFile(adbBinary: String, serial: String, localURL: URL, remoteDir: String = "/sdcard/Download") async throws -> CommandResult {
        let cleanDir = remoteDir.hasSuffix("/") ? String(remoteDir.dropLast()) : remoteDir
        return try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "push", localURL.path, "\(cleanDir)/"]
        )
    }

    func pullFile(adbBinary: String, serial: String, remotePath: String, destinationDir: URL) async throws -> URL? {
        let fileName = URL(fileURLWithPath: remotePath).lastPathComponent
        let destURL = destinationDir.appendingPathComponent(fileName)
        let res = try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "pull", remotePath, destURL.path]
        )
        return res.exitCode == 0 ? destURL : nil
    }

    func listRemoteDirectory(adbBinary: String, serial: String, path: String) async throws -> [RemoteFileItem] {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        let res = try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "ls -la '\(escaped)'"]
        )
        guard res.exitCode == 0 else { return [] }

        var items: [RemoteFileItem] = []
        let base = path.hasSuffix("/") ? String(path.dropLast()) : path
        for rawLine in res.output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            guard !line.hasPrefix("total ") else { continue }
            // Example: drwxrws--- 2 u0_a123 media_rw 3452 2026-12-18 01:00 Download
            // or:      -rw-rw---- 1 u0_a123 media_rw 12345 2026-12-18 01:00 photo.jpg
            let parts = line.split(maxSplits: 7, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 8 else { continue }
            let perms = parts[0]
            let isDir = perms.hasPrefix("d") || perms.hasPrefix("l")
            let sizeVal = Int64(parts[4])
            let namePart = parts[7]
            let cleanName = isDir && namePart.contains(" -> ")
                ? String(namePart.split(separator: " -> ", maxSplits: 1).first ?? Substring(namePart))
                : namePart
            if cleanName == "." || cleanName == ".." { continue }
            items.append(RemoteFileItem(
                name: cleanName,
                fullPath: "\(base)/\(cleanName)",
                isDirectory: isDir,
                sizeBytes: sizeVal
            ))
        }

        return items.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory && !$1.isDirectory }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func deleteRemoteFile(adbBinary: String, serial: String, remotePath: String) async throws -> CommandResult {
        let escaped = remotePath.replacingOccurrences(of: "'", with: "'\\''")
        return try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "rm -rf '\(escaped)'"]
        )
    }

    func captureLiveScreenshot(adbBinary: String, serial: String, destinationDir: URL) async throws -> (url: URL, pngData: Data)? {
        let res = try await ProcessRunner.runBinary(
            executable: adbBinary,
            arguments: ["-s", serial, "exec-out", "screencap", "-p"]
        )
        guard res.exitCode == 0, res.data.count > 100 else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let fileName = "S22-Screenshot-\(formatter.string(from: Date())).png"
        let destURL = destinationDir.appendingPathComponent(fileName)
        try res.data.write(to: destURL)
        return (destURL, res.data)
    }

    func wakeOrSleepScreen(adbBinary: String, serial: String, wake: Bool) async {
        let keycode = wake ? "KEYCODE_WAKEUP" : "KEYCODE_SLEEP"
        await sendKeyEvent(adbBinary: adbBinary, serial: serial, keycode: keycode)
    }

    func sendKeyEvent(adbBinary: String, serial: String, keycode: String) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "input", "keyevent", keycode]
        )
    }

    func listInstalledUserApps(adbBinary: String, serial: String) async -> [PinnedApp] {
        guard let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "pm", "list", "packages", "-3"]
        ), res.exitCode == 0 else {
            return []
        }

        let packages = res.output
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("package:") else { return nil }
                return String(trimmed.dropFirst("package:".count))
            }

        return packages.map { pkg in
            PinnedApp(name: Self.friendlyAppName(for: pkg), packageName: pkg)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func createRemoteDirectory(adbBinary: String, serial: String, path: String) async throws -> CommandResult {
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        return try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "mkdir -p '\(escaped)'"]
        )
    }

    func renameRemoteItem(adbBinary: String, serial: String, oldPath: String, newPath: String) async throws -> CommandResult {
        let escOld = oldPath.replacingOccurrences(of: "'", with: "'\\''")
        let escNew = newPath.replacingOccurrences(of: "'", with: "'\\''")
        return try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "mv '\(escOld)' '\(escNew)'"]
        )
    }

    func installAPK(adbBinary: String, serial: String, apkURL: URL) async throws -> CommandResult {
        try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "install", "-r", apkURL.path]
        )
    }

    func setDarkMode(adbBinary: String, serial: String, enabled: Bool) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "cmd", "uimode", "night", enabled ? "yes" : "no"]
        )
    }

    func setDoNotDisturb(adbBinary: String, serial: String, enabled: Bool) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "cmd", "notification", "set_dnd", enabled ? "on" : "off"]
        )
    }

    func measureLatencyMs(ip: String) async -> Int? {
        guard let res = try? await ProcessRunner.run(
            executable: "/sbin/ping",
            arguments: ["-c", "1", "-W", "1000", ip]
        ), res.exitCode == 0 else {
            return nil
        }
        // Parse "time=12.345 ms"
        guard let range = res.output.range(of: "time=") else { return nil }
        let after = res.output[range.upperBound...]
        guard let numStr = after.split(separator: " ").first,
              let val = Double(numStr) else {
            return nil
        }
        return max(1, Int(val.rounded()))
    }

    func isPhoneCallOrMediaActive(adbBinary: String, serial: String) async -> Bool {
        // Check active call state (1 = RINGING, 2 = OFFHOOK)
        if let callRes = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "dumpsys telephony.registry | grep -m 1 mCallState="]
        ), callRes.exitCode == 0 {
            if callRes.output.contains("mCallState=1") || callRes.output.contains("mCallState=2") {
                return true
            }
        }
        return false
    }

    private static func friendlyAppName(for package: String) -> String {
        let known: [String: String] = [
            "com.whatsapp": "WhatsApp",
            "org.telegram.messenger": "Telegram",
            "com.google.android.youtube": "YouTube",
            "com.android.chrome": "Chrome",
            "com.instagram.android": "Instagram",
            "com.spotify.music": "Spotify",
            "com.zhiliaoapp.musically": "TikTok",
            "com.discord": "Discord",
            "com.Slack": "Slack"
        ]
        if let mapped = known[package] { return mapped }
        let last = package.split(separator: ".").last.map(String.init) ?? package
        return last.prefix(1).uppercased() + last.dropFirst()
    }

    func pullLatestScreenshot(adbBinary: String, serial: String, destinationDir: URL) async throws -> String? {
        let findResult = try await ProcessRunner.run(
            executable: adbBinary,
            arguments: [
                "-s", serial, "shell",
                "ls -t /sdcard/DCIM/Screenshots/*.png /sdcard/DCIM/Screenshots/*.jpg /sdcard/Pictures/Screenshots/*.png 2>/dev/null | head -n 1"
            ]
        )

        let remotePath = findResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !remotePath.isEmpty, remotePath.hasPrefix("/") else {
            return nil
        }

        let fileName = URL(fileURLWithPath: remotePath).lastPathComponent
        let destURL = destinationDir.appendingPathComponent(fileName)
        let pullResult = try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "pull", remotePath, destURL.path]
        )

        guard pullResult.exitCode == 0 else {
            return nil
        }
        return destURL.path
    }

    func openURL(adbBinary: String, serial: String, url: String) async throws -> CommandResult {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: trimmed),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return CommandResult(exitCode: 1, output: "Blocked non-http(s) URL")
        }
        // `adb shell` joins arguments and passes them to `/system/bin/sh -c`, so
        // quote the URL with single quotes to prevent shell metacharacter execution.
        return try await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "am start -a android.intent.action.VIEW -d \(shq(trimmed))"]
        )
    }

    func ensureFreeformDesktopSettings(adbBinary: String, serial: String) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: [
                "-s", serial, "shell",
                "settings put global enable_freeform_support 1; settings put global force_desktop_mode_on_external_displays 1; settings put global force_resizable_activities 1; settings put global enable_non_resizable_multi_window 1"
            ]
        )
    }

    /// Re-initializes a clean DeX virtual-display state before launching scrcpy:
    /// clears any orphaned scrcpy server, ensures One UI 8 desktop/freeform flags,
    /// and keeps Display #0 (phone) at its native density.
    func prepareCleanDexSession(adbBinary: String, serial: String) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: [
                "-s", serial, "shell",
                "pkill -f com.genymobile.scrcpy.Server 2>/dev/null || true; settings put global enable_freeform_support 1; settings put global force_desktop_mode_on_external_displays 1; settings put global force_resizable_activities 1; settings put global enable_non_resizable_multi_window 1; wm density reset -d 0 2>/dev/null || true"
            ]
        )
    }

    func inspectDisplayTasks(adbBinary: String, serial: String) async -> AndroidDisplayTasks {
        guard let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "dumpsys activity activities | grep -E 'Display #|Task\\{'"]
        ), res.exitCode == 0 else {
            return AndroidDisplayTasks(dexDisplayID: nil, dexTopTaskID: nil, phoneTopTaskID: nil, dexRunningApps: [])
        }

        var currentDisplay: Int?
        var dexDisplayID: Int?
        var dexTopTaskID: Int?
        var phoneTopTaskID: Int?
        var dexApps: [RunningDexApp] = []
        var seenPackages: Set<String> = []

        for rawLine in res.output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if let displayRange = line.range(of: "Display #") {
                let tail = line[displayRange.upperBound...]
                let digits = tail.prefix(while: \.isNumber)
                if let id = Int(digits) {
                    currentDisplay = id
                    if id != 0 {
                        dexDisplayID = id
                    }
                }
                continue
            }

            guard let display = currentDisplay,
                  line.contains("type=standard"),
                  let hashRange = line.range(of: " #") else {
                continue
            }

            let tail = line[hashRange.upperBound...]
            let taskDigits = tail.prefix(while: \.isNumber)
            guard let taskID = Int(taskDigits) else { continue }

            let isVisible = line.contains("visible=true")
            if display == 0 {
                if phoneTopTaskID == nil || isVisible {
                    if phoneTopTaskID == nil { phoneTopTaskID = taskID }
                }
            } else {
                if dexTopTaskID == nil && isVisible {
                    dexTopTaskID = taskID
                } else if dexTopTaskID == nil {
                    dexTopTaskID = taskID
                }
                if let pkg = Self.extractPackageName(fromTaskLine: line),
                   pkg != "com.sec.android.app.launcher",
                   !seenPackages.contains(pkg) {
                    seenPackages.insert(pkg)
                    dexApps.append(
                        RunningDexApp(
                            taskID: taskID,
                            packageName: pkg,
                            displayName: Self.friendlyAppName(for: pkg),
                            isVisible: isVisible
                        )
                    )
                }
            }
        }

        return AndroidDisplayTasks(
            dexDisplayID: dexDisplayID,
            dexTopTaskID: dexTopTaskID,
            phoneTopTaskID: phoneTopTaskID,
            dexRunningApps: dexApps
        )
    }

    func focusDexApp(adbBinary: String, serial: String, app: RunningDexApp, displayID: Int?) async -> Bool {
        let did = displayID ?? 0
        guard isValidAndroidPackageName(app.packageName) else { return false }
        let cmd = "am task focus \(app.taskID) 2>/dev/null || { COMP=$(cmd package resolve-activity --brief \(shq(app.packageName)) | tail -n 1); am start --display \(did) --windowingMode 5 -n \"$COMP\"; }"
        let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", cmd])
        return res?.exitCode == 0
    }

    func closeDexApp(adbBinary: String, serial: String, app: RunningDexApp) async -> Bool {
        guard isValidAndroidPackageName(app.packageName) else { return false }
        let cmd = "am task remove \(app.taskID) 2>/dev/null || am force-stop \(shq(app.packageName))"
        let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", cmd])
        return res?.exitCode == 0
    }

    private static func extractPackageName(fromTaskLine line: String) -> String? {
        // Format: "A=10311:com.samsung.android.app.notes" or "I=com.pkg/.Activity"
        if let aRange = line.range(of: " A=") {
            let afterA = line[aRange.upperBound...]
            let token = afterA.prefix(while: { !$0.isWhitespace })
            if let colon = token.firstIndex(of: ":") {
                let pkg = String(token[token.index(after: colon)...])
                if !pkg.isEmpty { return pkg }
            }
        }
        if let iRange = line.range(of: " I=") {
            let afterI = line[iRange.upperBound...]
            let token = afterI.prefix(while: { !$0.isWhitespace })
            if let slash = token.firstIndex(of: "/") {
                let pkg = String(token[..<slash])
                if !pkg.isEmpty { return pkg }
            }
        }
        return nil
    }

    func readDisplayPixelSize(adbBinary: String, serial: String, displayID: Int) async -> (width: Int, height: Int) {
        if let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "wm size -d \(displayID)"]
        ), res.exitCode == 0 {
            let lines = res.output.split(whereSeparator: \.isNewline).reversed()
            for line in lines {
                if let colon = line.lastIndex(of: ":") {
                    let dims = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    let parts = dims.split(separator: "x")
                    if parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]), w > 0, h > 0 {
                        return (w, h)
                    }
                }
            }
        }
        return (1920, 1080)
    }

    func snapActiveDexWindow(adbBinary: String, serial: String, snap: AndroidWindowSnap) async -> Bool {
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let displayID = info.dexDisplayID, let taskID = info.dexTopTaskID else {
            return false
        }
        let size = await readDisplayPixelSize(adbBinary: adbBinary, serial: serial, displayID: displayID)
        let w = size.width
        let h = max(size.height - 76, 400) // Reserve Android 16 taskbar height

        let rect: (Int, Int, Int, Int) = switch snap {
        case .left: (0, 0, w / 2, h)
        case .right: (w / 2, 0, w, h)
        case .maximize: (0, 0, w, h)
        case .center: (w / 8, h / 10, (w * 7) / 8, (h * 9) / 10)
        }

        let cmd = "am task resizeable \(taskID) 3 && am task resize \(taskID) \(rect.0) \(rect.1) \(rect.2) \(rect.3)"
        let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", cmd])
        return res?.exitCode == 0
    }

    /// Checks a newly displayed DeX task's bounds once and resizes it cleanly above the taskbar
    /// ONLY if its bottom edge overflows into the bottom taskbar zone (`height - 76`).
    func fitDexTaskIfOverflowing(adbBinary: String, serial: String) async -> Bool {
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let displayID = info.dexDisplayID, let taskID = info.dexTopTaskID else {
            return false
        }
        let size = await readDisplayPixelSize(adbBinary: adbBinary, serial: serial, displayID: displayID)
        let taskbarReserve = 76
        let usableBottom = max(size.height - taskbarReserve, 400)

        let boundsCmd = "dumpsys activity activities | awk '/Display #\(displayID)/{f=1;next} /Display #[0-9]+/{f=0} f' | grep -A2 '#\(taskID) ' | grep -oE 'Rect\\([0-9]+, [0-9]+ - [0-9]+, [0-9]+\\)' | head -n 1"
        guard let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", boundsCmd]),
              res.exitCode == 0 else {
            return false
        }
        let trimmed = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(pattern: #"Rect\((\d+), (\d+) - (\d+), (\d+)\)"#),
              let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let bRange = Range(m.range(at: 4), in: trimmed),
              let bottom = Int(trimmed[bRange]),
              bottom > usableBottom else {
            return false
        }

        let left = size.width / 8
        let top = max(44, size.height / 20)
        let right = (size.width * 7) / 8
        let newBottom = max(usableBottom - 26, top + 300)
        let resizeCmd = "am task resizeable \(taskID) 3 && am task resize \(taskID) \(left) \(top) \(right) \(newBottom)"
        let r = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", resizeCmd])
        return r?.exitCode == 0
    }

    func forceTopDexTaskResizable(adbBinary: String, serial: String) async -> Bool {
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let taskID = info.dexTopTaskID else { return false }
        let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "am task resizeable \(taskID) 3"]
        )
        return res?.exitCode == 0
    }

    func pullPhoneAppToDex(adbBinary: String, serial: String) async -> Bool {
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let displayID = info.dexDisplayID, let phoneTaskID = info.phoneTopTaskID else {
            return false
        }
        let cmd = "am task resizeable \(phoneTaskID) 3 && am display move-stack \(phoneTaskID) \(displayID)"
        let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", cmd])
        return res?.exitCode == 0
    }

    func launchAppFreeformOnDex(adbBinary: String, serial: String, packageName: String) async -> Bool {
        guard isValidAndroidPackageName(packageName) else { return false }
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let displayID = info.dexDisplayID else { return false }
        let cmd = "COMP=$(cmd package resolve-activity --brief \(shq(packageName)) | tail -n 1); am start --display \(displayID) --windowingMode 5 -n \"$COMP\""
        let res = try? await ProcessRunner.run(executable: adbBinary, arguments: ["-s", serial, "shell", cmd])
        return res?.exitCode == 0
    }

    /// Zooms the active DeX virtual display in or out via Android keycombination
    /// (Ctrl + '=' = 113 70; Ctrl + '-' = 113 69 — verified on One UI 8 Samsung Notes & browsers).
    func zoomDexDisplay(adbBinary: String, serial: String, displayID: Int, zoomIn: Bool) async -> Bool {
        let key = zoomIn ? 70 : 69
        let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "input", "-d", "\(displayID)", "keycombination", "113", "\(key)"]
        )
        return res?.exitCode == 0
    }

    func setDisplayDensity(adbBinary: String, serial: String, dpi: Int) async -> Bool {
        let info = await inspectDisplayTasks(adbBinary: adbBinary, serial: serial)
        guard let displayID = info.dexDisplayID else { return false }
        let clamped = min(max(dpi, 100), 320)
        let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "wm density \(clamped) -d \(displayID)"]
        )
        return res?.exitCode == 0
    }

    func setWindowBlurDisabled(adbBinary: String, serial: String, disabled: Bool) async {
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "wm disable-blur \(disabled ? 1 : 0)"]
        )
    }

    func setAndroidPointerTuning(adbBinary: String, serial: String, speed: Int, scrollSpeed: Int) async {
        let s = min(max(speed, -7), 7)
        let sc = min(max(scrollSpeed, 1), 5)
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "settings put system pointer_speed \(s); settings put system mouse_scrolling_speed \(sc)"]
        )
    }

    func refreshPhoneDisplayUI(adbBinary: String, serial: String) async {
        // Force One UI SystemUI to re-layout Display #0 notifications and edge-gesture insets
        _ = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "wm density 440 -d 0 && wm density reset -d 0"]
        )
    }

    func parseDevices(_ output: String) -> [ADBDevice] {
        output
            .split(whereSeparator: \.isNewline)
            .dropFirst()
            .compactMap { rawLine -> ADBDevice? in
                let parts = rawLine.split(whereSeparator: \.isWhitespace).map(String.init)
                guard parts.count >= 2 else { return nil }
                let serial = parts[0]
                let state = parts[1]
                let modelPart = parts.first(where: { $0.hasPrefix("model:") })?
                    .replacingOccurrences(of: "model:", with: "")
                    .replacingOccurrences(of: "_", with: " ")
                return ADBDevice(serial: serial, state: state, model: modelPart)
            }
    }

    private func shq(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }

    private func isValidAndroidPackageName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 255 else { return false }
        return name.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "_"
        }
    }

    private func isValidIPv4(_ value: String) -> Bool {
        let octets = value.split(separator: ".")
        guard octets.count == 4 else { return false }
        return octets.allSatisfy { part in
            guard let num = Int(part), num >= 0, num <= 255 else { return false }
            return true
        }
    }
}
