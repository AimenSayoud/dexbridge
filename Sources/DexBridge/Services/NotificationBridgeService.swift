import Foundation
@preconcurrency import UserNotifications

struct PhoneNotificationItem: Identifiable, Equatable, Sendable {
    let id: String
    let packageName: String
    let title: String
    let text: String
    let otpCode: String?
}

actor NotificationBridgeService {
    private var seenKeys: Set<String> = []
    private var didPrimeInitialSet = false

    func reset() {
        seenKeys.removeAll()
        didPrimeInitialSet = false
    }

    func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    func pollNewNotifications(adbBinary: String, serial: String) async -> [PhoneNotificationItem] {
        guard let res = try? await ProcessRunner.run(
            executable: adbBinary,
            arguments: ["-s", serial, "shell", "dumpsys", "notification", "--noredact"]
        ), res.exitCode == 0 else {
            return []
        }

        let parsed = parseNotifications(res.output)
        if !didPrimeInitialSet {
            for item in parsed {
                seenKeys.insert(item.id)
            }
            didPrimeInitialSet = true
            return []
        }

        var fresh: [PhoneNotificationItem] = []
        for item in parsed where !seenKeys.contains(item.id) {
            seenKeys.insert(item.id)
            fresh.append(item)
        }
        if seenKeys.count > 400 {
            seenKeys.removeAll()
            for item in parsed {
                seenKeys.insert(item.id)
            }
        }
        return fresh
    }

    func postMacNotification(
        title: String,
        body: String,
        identifier: String,
        categoryIdentifier: String? = nil,
        userInfo: [String: String] = [:]
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let categoryIdentifier {
            content.categoryIdentifier = categoryIdentifier
        }
        if !userInfo.isEmpty {
            content.userInfo = userInfo
        }

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    private func parseNotifications(_ output: String) -> [PhoneNotificationItem] {
        var results: [PhoneNotificationItem] = []
        var currentPkg: String?
        var currentKey: String?
        var currentTitle: String?
        var currentText: String?

        func flush() {
            guard let pkg = currentPkg,
                  let title = currentTitle,
                  let text = currentText,
                  !title.isEmpty || !text.isEmpty else {
                return
            }
            if isNoisySystemPackage(pkg) { return }
            let dedupeID = "\(currentKey ?? pkg)::\(title)::\(text)"
            let otp = extractOTP(from: "\(title) \(text)")
            results.append(PhoneNotificationItem(
                id: dedupeID,
                packageName: pkg,
                title: title,
                text: text,
                otpCode: otp
            ))
        }

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("NotificationRecord(") {
                flush()
                currentPkg = extractField("pkg=", in: line)
                currentKey = extractField("key=", in: line)
                currentTitle = nil
                currentText = nil
            } else if line.hasPrefix("android.title=") {
                currentTitle = extractValue(after: "android.title=", in: line)
            } else if line.hasPrefix("android.text=") {
                currentText = extractValue(after: "android.text=", in: line)
            }
        }
        flush()
        return results
    }

    private func extractField(_ prefix: String, in line: String) -> String? {
        guard let range = line.range(of: prefix) else { return nil }
        let after = line[range.upperBound...]
        return after.split(whereSeparator: { $0 == " " || $0 == ")" }).first.map(String.init)
    }

    private func extractValue(after prefix: String, in line: String) -> String? {
        guard let range = line.range(of: prefix) else { return nil }
        var val = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        if let paren = val.range(of: " (") {
            val = String(val[..<paren.lowerBound])
        }
        if val.hasPrefix("String ("), val.hasSuffix(")") {
            val = String(val.dropFirst("String (".count).dropLast())
        }
        return val == "null" ? nil : val
    }

    private func isNoisySystemPackage(_ pkg: String) -> Bool {
        let ignored: Set<String> = [
            "android",
            "com.android.systemui",
            "com.samsung.android.mdx",
            "com.sec.android.app.launcher"
        ]
        return ignored.contains(pkg)
    }

    private func extractOTP(from text: String) -> String? {
        let lower = text.lowercased()
        let keywords = ["code", "otp", "verify", "verification", "pin", "passcode", "token", "رمز", "كود"]
        guard keywords.contains(where: { lower.contains($0) }) else { return nil }

        let pattern = #"\b(\d{4,8})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }
}
