import AppKit
import Darwin
import Foundation
import IOKit.ps

struct InterfaceByteCounts: Sendable {
    let rxBytes: UInt64
    let txBytes: UInt64
}

struct NowPlayingInfo: Equatable, Sendable {
    let title: String
    let artist: String
    let source: String
    let isPlaying: Bool
}

struct MacTelemetrySnapshot: Sendable {
    let cpuPercent: Int
    let ramPercent: Int
    let ramUsedGb: Double
    let ramTotalGb: Double
    let batteryPercent: Int
    let isCharging: Bool
    let activeDisplay: String
}

enum SystemMonitorService {
    private static let cpuLock = NSLock()
    nonisolated(unsafe) private static var prevCpuTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    static func readMacTelemetry() -> MacTelemetrySnapshot {
        let cpu = readCpuPercent()
        let (ramPct, ramUsed, ramTotal) = readMemoryStats()
        let (batPct, charging) = readBatteryStats()
        let display = NSScreen.main?.localizedName ?? NSScreen.screens.first?.localizedName ?? "Built-in Display"
        return MacTelemetrySnapshot(
            cpuPercent: cpu,
            ramPercent: ramPct,
            ramUsedGb: ramUsed,
            ramTotalGb: ramTotal,
            batteryPercent: batPct,
            isCharging: charging,
            activeDisplay: display
        )
    }

    private static func readCpuPercent() -> Int {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0
        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCpuInfo
        )
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return 0 }
        defer {
            let size = vm_size_t(numCpuInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0
        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            user &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            system &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            idle &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            nice &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }

        cpuLock.lock()
        defer { cpuLock.unlock() }
        let current = (user: user, system: system, idle: idle, nice: nice)
        guard let prev = prevCpuTicks else {
            prevCpuTicks = current
            return 0
        }
        prevCpuTicks = current

        let dUser = user >= prev.user ? user - prev.user : 0
        let dSys = system >= prev.system ? system - prev.system : 0
        let dIdle = idle >= prev.idle ? idle - prev.idle : 0
        let dNice = nice >= prev.nice ? nice - prev.nice : 0
        let total = dUser + dSys + dIdle + dNice
        guard total > 0 else { return 0 }
        return Int((Double(dUser + dSys + dNice) / Double(total) * 100.0).rounded())
    }

    private static func readMemoryStats() -> (percent: Int, usedGb: Double, totalGb: Double) {
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        let totalGb = Double(totalBytes) / 1_073_741_824.0
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else {
            return (0, 0, (totalGb * 10).rounded() / 10)
        }
        var pageSize: vm_size_t = 4096
        host_page_size(mach_host_self(), &pageSize)
        let usedPages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let usedBytes = usedPages * UInt64(pageSize)
        let usedGb = Double(usedBytes) / 1_073_741_824.0
        let pct = totalBytes > 0 ? Int((Double(usedBytes) / Double(totalBytes) * 100.0).rounded()) : 0
        return (min(max(pct, 0), 100), (usedGb * 10).rounded() / 10, (totalGb * 10).rounded() / 10)
    }

    private static func readBatteryStats() -> (percent: Int, isCharging: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return (100, true)
        }
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
               let current = desc[kIOPSCurrentCapacityKey] as? Int,
               let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
               maxCap > 0 {
                let pct = Int((Double(current) / Double(maxCap) * 100.0).rounded())
                let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                return (pct, charging)
            }
        }
        return (100, true)
    }
    static func readWiFiBytes(interfaceName: String = "en0") -> InterfaceByteCounts? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return nil
        }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let name = String(cString: current.pointee.ifa_name)
            if name == interfaceName,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let dataPtr = current.pointee.ifa_data {
                let networkData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                return InterfaceByteCounts(
                    rxBytes: UInt64(networkData.ifi_ibytes),
                    txBytes: UInt64(networkData.ifi_obytes)
                )
            }
            ptr = current.pointee.ifa_next
        }
        return nil
    }

    static func pauseMacMediaIfPlaying() async {
        let hasMediaApp = await MainActor.run {
            NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "com.spotify.client" || $0.bundleIdentifier == "com.apple.Music"
            }
        }
        guard hasMediaApp else { return }
        // Pause Spotify or Apple Music only if currently playing (prevents accidental play-toggling)
        let script = """
        if application "Spotify" is running then
            tell application "Spotify"
                if player state is playing then pause
            end tell
        end if
        if application "Music" is running then
            tell application "Music"
                if player state is playing then pause
            end tell
        end if
        """
        _ = try? await ProcessRunner.run(
            executable: "/usr/bin/osascript",
            arguments: ["-e", script]
        )
    }

    static func readMacNowPlaying() async -> NowPlayingInfo? {
        let hasMediaApp = await MainActor.run {
            NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "com.spotify.client" || $0.bundleIdentifier == "com.apple.Music"
            }
        }
        guard hasMediaApp else { return nil }
        let script = """
        if application "Spotify" is running then
            tell application "Spotify"
                if player state is playing then
                    return "Spotify||" & name of current track & "||" & artist of current track & "||1"
                end if
            end tell
        end if
        if application "Music" is running then
            tell application "Music"
                if player state is playing then
                    return "Music||" & name of current track & "||" & artist of current track & "||1"
                end if
            end tell
        end if
        return ""
        """
        guard let res = try? await ProcessRunner.run(
            executable: "/usr/bin/osascript",
            arguments: ["-e", script]
        ), res.exitCode == 0 else {
            return nil
        }
        let line = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        let parts = line.components(separatedBy: "||")
        guard parts.count >= 4 else { return nil }
        return NowPlayingInfo(
            title: parts[1],
            artist: parts[2],
            source: parts[0],
            isPlaying: parts[3] == "1"
        )
    }
}
