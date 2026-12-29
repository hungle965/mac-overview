import CoreWLAN
import Foundation
import IOKit.ps
import SystemConfiguration

// Undocumented IOKit calls: Apple has no public API for die temperature or accessory batteries.
@_silgen_name("IOHIDEventSystemClientCreate")
private func HIDClientCreate(_ allocator: CFAllocator?) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDEventSystemClientSetMatching")
private func HIDClientSetMatching(_ client: CFTypeRef, _ matching: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices")
private func HIDClientCopyServices(_ client: CFTypeRef) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty")
private func HIDServiceCopyProperty(_ service: CFTypeRef, _ key: CFString) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDServiceClientCopyEvent")
private func HIDServiceCopyEvent(_ service: CFTypeRef, _ type: Int64, _ options: Int32, _ timestamp: Int64) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDEventGetFloatValue")
private func HIDEventGetFloatValue(_ event: CFTypeRef, _ field: Int32) -> Double
@_silgen_name("IOPSCopyPowerSourcesByType")
private func PSCopyPowerSourcesByType(_ type: Int32) -> Unmanaged<CFTypeRef>?

struct Battery { var percent: Int; var plugged: Bool; var status: String }
struct Device: Identifiable { var id: String { name }; var name: String; var kind: String; var battery: Int? }
struct Security { var checks: [(name: String, on: Bool)]; var definitions: String? }
struct Speed { var down: Double; var up: Double }  // bits per second

/// Hottest CPU/SoC die sensor, in °C.
final class TemperatureSensor {
    private let client: CFTypeRef?
    private let dieSensors: [CFTypeRef]

    init() {
        client = HIDClientCreate(nil)?.takeRetainedValue()
        guard let client else { dieSensors = []; return }
        _ = HIDClientSetMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let services = (HIDClientCopyServices(client)?.takeRetainedValue() as? [AnyObject]) ?? []
        dieSensors = services.filter {
            let name = HIDServiceCopyProperty($0, "Product" as CFString)?.takeRetainedValue() as? String ?? ""
            return name.contains("tdie") || name.contains("MTR Temp")  // M2 and later / M1 names
        }
    }

    func read() -> Double? {
        let temperatureEvent: Int64 = 15
        return dieSensors.compactMap {
            HIDServiceCopyEvent($0, temperatureEvent, 0, 0)
                .map { HIDEventGetFloatValue($0.takeRetainedValue(), Int32(temperatureEvent << 16)) }
        }
        .filter { (1...130).contains($0) }
        .max()
    }
}

/// CPU load since the previous call.
struct CPUMeter {
    private var last: [UInt32]?

    mutating func read() -> Double? {
        var info = host_cpu_load_info()
        guard hostStats(HOST_CPU_LOAD_INFO, &info) else { return nil }
        let t = info.cpu_ticks
        let now = [t.0, t.1, t.2, t.3]  // user, system, idle, nice
        defer { last = now }
        guard let last else { return nil }
        let delta = zip(now, last).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        return total > 0 ? 1 - delta[Int(CPU_STATE_IDLE)] / total : nil
    }
}

/// Bytes per second across the physical (en*) interfaces since the previous call.
struct NetworkMeter {
    private var last: [String: (rx: UInt32, tx: UInt32)] = [:]
    private var lastTime: ContinuousClock.Instant?

    mutating func read() -> (down: Double, up: Double)? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return nil }
        defer { freeifaddrs(head) }
        var now: [String: (rx: UInt32, tx: UInt32)] = [:]
        for p in sequence(first: head, next: { $0?.pointee.ifa_next }) {
            guard let ifa = p?.pointee, ifa.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self).pointee else { continue }
            let name = String(cString: ifa.ifa_name)
            if name.hasPrefix("en") { now[name] = (data.ifi_ibytes, data.ifi_obytes) }
        }
        let time = ContinuousClock.now
        defer { last = now; lastTime = time }
        guard let lastTime else { return nil }
        let elapsed = (time - lastTime) / .seconds(1)
        guard elapsed > 0 else { return nil }
        var rx = 0.0, tx = 0.0
        for (name, n) in now {
            guard let l = last[name] else { continue }
            rx += Double(n.rx &- l.rx)  // counters are 32-bit and wrap
            tx += Double(n.tx &- l.tx)
        }
        return (rx / elapsed, tx / elapsed)
    }
}

private func hostStats<T>(_ flavor: Int32, _ info: inout T) -> Bool {
    var count = mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<integer_t>.size)
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    return withUnsafeMutableBytes(of: &info) { raw in
        let p = raw.baseAddress!.assumingMemoryBound(to: integer_t.self)
        return flavor == HOST_VM_INFO64
            ? host_statistics64(host, flavor, p, &count) == KERN_SUCCESS
            : host_statistics(host, flavor, p, &count) == KERN_SUCCESS
    }
}

enum Sensors {
    static func diskAvailable() -> Int64? {
        try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
    }

    static func diskTotal() -> Int64? {
        (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity).map(Int64.init)
    }

    static func diskName() -> String {
        (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? "Disk"
    }

    /// Total minus app, wired and compressed memory, the way Activity Monitor counts "used".
    static func memoryAvailable() -> Int64? {
        var vm = vm_statistics64()
        guard hostStats(HOST_VM_INFO64, &vm) else { return nil }
        let used = Int64(vm.internal_page_count) - Int64(vm.purgeable_count)
            + Int64(vm.wire_count) + Int64(vm.compressor_page_count)
        return Int64(ProcessInfo.processInfo.physicalMemory) - used * Int64(getpagesize())
    }

    static func battery() -> Battery? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let d = descriptions(blob).first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
              let percent = percent(d) else { return nil }
        let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let charging = d[kIOPSIsChargingKey] as? Bool ?? false
        var status = charging ? "charging" : plugged ? "plugged in" : "on battery"
        let minutes = d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
        if minutes > 0, charging || !plugged {
            status = "\(minutes / 60):" + String(format: "%02d", minutes % 60) + (charging ? " to full" : " left")
        }
        return Battery(percent: percent, plugged: plugged, status: status)
    }

    /// Connected Bluetooth devices, plus any other accessory that reports a battery to macOS.
    static func devices() -> [Device] {
        var found: [String: Device] = [:]
        if let data = run("/usr/sbin/system_profiler", "-json", "SPBluetoothDataType").data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let controllers = json["SPBluetoothDataType"] as? [[String: Any]] {
            for entry in controllers.flatMap({ $0["device_connected"] as? [[String: [String: Any]]] ?? [] }) {
                for (name, info) in entry {
                    // AirPods report each bud separately; show the lower one.
                    let levels = ["device_batteryLevelMain", "device_batteryLevelLeft", "device_batteryLevelRight"]
                        .compactMap { info[$0] as? String }.compactMap { Int($0.filter(\.isNumber)) }
                    found[name] = Device(name: name, kind: info["device_minorType"] as? String ?? "", battery: levels.min())
                }
            }
        }
        let accessories: Int32 = 4
        if let blob = PSCopyPowerSourcesByType(accessories)?.takeRetainedValue() {
            for d in descriptions(blob) where d[kIOPSTypeKey] as? String != kIOPSInternalBatteryType {
                guard let name = d[kIOPSNameKey] as? String, let level = percent(d) else { continue }
                found[name, default: Device(name: name, kind: d["Accessory Category"] as? String ?? "")].battery = level
            }
        }
        return found.values.sorted { $0.name < $1.name }
    }

    static func chipName() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var bytes = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0)
        return String(cString: bytes)
    }

    static func network() -> (title: String, isWiFi: Bool, needsPermission: Bool) {
        let state = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        let primary = state?["PrimaryInterface"] as? String
        let wifi = CWWiFiClient.shared().interface()
        if let wifi, wifi.wlanChannel() != nil, primary == nil || primary == wifi.interfaceName || primary!.hasPrefix("utun") {
            // macOS only reveals the network name to apps with Location permission.
            return (wifi.ssid() ?? "Wi-Fi", true, wifi.ssid() == nil)
        }
        guard let primary else { return ("Offline", false, false) }
        return (primary.hasPrefix("en") ? "Ethernet" : "Network", false, false)
    }

    static func security() -> Security {
        let xprotect = run("/usr/bin/xprotect", "version")  // "Version: 5380 Installed: 2026-12-18 14:58:13 +0000"
        let words = xprotect.split(whereSeparator: \.isWhitespace)
        return Security(
            checks: [
                ("Gatekeeper", run("/usr/sbin/spctl", "--status").contains("assessments enabled")),
                ("FileVault", run("/usr/bin/fdesetup", "status").contains("FileVault is On")),
                ("SIP", run("/usr/bin/csrutil", "status").contains("status: enabled")),
            ],
            definitions: words.count >= 4 && words[0] == "Version:" ? "XProtect \(words[1]), installed \(words[3])" : nil)
    }

    /// Runs Apple's built-in networkQuality tool, which transfers real data for several seconds.
    static func speedTest() -> Speed? {
        guard let data = run("/usr/bin/networkQuality", "-c").data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let down = json["dl_throughput"] as? Double, let up = json["ul_throughput"] as? Double,
              down > 0 else { return nil }
        return Speed(down: down, up: up)
    }

    private static func descriptions(_ blob: CFTypeRef) -> [[String: Any]] {
        let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] ?? []
        return sources.compactMap { IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any] }
    }

    private static func percent(_ d: [String: Any]) -> Int? {
        guard let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { return nil }
        return now * 100 / max
    }

    private static func run(_ path: String, _ args: String...) -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
