import SwiftUI

struct PanelView: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if monitor.mood.picture != nil {
                FaceSection(mood: monitor.mood, sample: monitor.history.last)
            } else {
                CPUSection(history: monitor.history)
            }
            VStack(spacing: 11) {
                Meter(name: "Memory", value: free(monitor.memory, of: monitor.memoryTotal, .memory),
                      fill: used(monitor.memory, of: monitor.memoryTotal), warns: monitor.memoryIsLow)
                Meter(name: monitor.diskName, value: free(monitor.disk, of: monitor.diskTotal, .file),
                      fill: used(monitor.disk, of: monitor.diskTotal), warns: monitor.diskIsLow)
                if let battery = monitor.battery {
                    Meter(name: "Battery", value: "\(battery.percent)%, \(battery.status)",
                          fill: Double(battery.percent) / 100, warns: monitor.batteryIsLow)
                }
            }
            Divider()
            NetworkSection(monitor: monitor)
            if let devices = monitor.devices, !devices.isEmpty {
                Divider()
                DeviceList(devices: devices)
            }
            Divider()
            SecurityLine(security: monitor.security)
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .padding(20)
        .frame(width: 316)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text(monitor.verdict.text)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(monitor.verdict.isProblem ? Palette.alert : .primary)
                Text(monitor.chip).foregroundStyle(Palette.quiet)
            }
            Spacer()
            SettingsMenu(monitor: monitor)
        }
    }

    private func free(_ bytes: Int64?, of total: Int64?, _ style: ByteCountFormatStyle.Style) -> String {
        guard let bytes, let total else { return "–" }
        // Whole gigabytes: decimals here only flicker.
        let unit = style == .memory ? 1_073_741_824.0 : 1_000_000_000.0
        return "\(Int((Double(bytes) / unit).rounded())) GB free of \(Int((Double(total) / unit).rounded()))"
    }

    private func used(_ free: Int64?, of total: Int64?) -> Double {
        guard let free, let total, total > 0 else { return 0 }
        return 1 - Double(free) / Double(total)
    }
}

enum Palette {
    static let alert = adaptive(light: (0.80, 0.20, 0.12), dark: (1.00, 0.50, 0.42))
    static let teal = adaptive(light: (0.02, 0.48, 0.52), dark: (0.38, 0.86, 0.86))
    static let amber = adaptive(light: (0.80, 0.44, 0.02), dark: (1.00, 0.75, 0.34))
    static let quiet = Color.primary.opacity(0.68)
    /// Laid over the glass so text stays readable on busy wallpapers.
    static let glassTint = NSColor(name: nil) { $0.isDark ? NSColor(white: 0.10, alpha: 0.50) : NSColor(white: 1, alpha: 0.50) }

    private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) {
            let c = $0.isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }

    static func heat(_ celsius: Double?) -> Color {
        switch celsius {
        case nil: .secondary
        case let t? where t >= 90: alert
        case let t? where t >= 75: amber
        default: teal
        }
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Bar height is load, bar colour is how hot the chip was at that moment.
struct CPUSection: View {
    let history: [Sample]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(history.last.map { "\(Int(($0.load * 100).rounded()))%" } ?? "–")
                    .font(.system(size: 34, weight: .medium))
                    .contentTransition(.numericText())
                Text("CPU").foregroundStyle(Palette.quiet)
                Spacer()
                if let t = history.last?.temperature {
                    Circle().fill(Palette.heat(t)).frame(width: 8, height: 8)
                    Text("\(Int(t.rounded()))°C").font(.system(size: 15, weight: .medium))
                }
            }
            Canvas { context, size in
                let slot = size.width / CGFloat(Monitor.historyLength)
                for i in 0..<Monitor.historyLength {
                    let index = i - (Monitor.historyLength - history.count)
                    let x = CGFloat(i) * slot
                    guard index >= 0 else {
                        context.fill(Path(CGRect(x: x, y: size.height - 1, width: slot - 1.5, height: 1)), with: .color(.primary.opacity(0.15)))
                        continue
                    }
                    let sample = history[index]
                    let height = max(2, size.height * sample.load)
                    let bar = CGRect(x: x, y: size.height - height, width: slot - 1.5, height: height)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1), with: .color(Palette.heat(sample.temperature)))
                }
            }
            .frame(height: 46)
            .accessibilityLabel("CPU load over the last two minutes")
            .help("Last 2 minutes. Height is load. Colour is temperature: teal below 75°C, amber from 75°C, red from 90°C.")
        }
    }
}

/// Stands in for the CPU graph when the app has faces.
struct FaceSection: View {
    let mood: Mood
    let sample: Sample?

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(sample.map { "\(Int(($0.load * 100).rounded()))%" } ?? "–")
                        .font(.system(size: 40, weight: .medium))
                        .contentTransition(.numericText())
                    Text("CPU").foregroundStyle(Palette.quiet)
                }
                if let t = sample?.temperature {
                    HStack(spacing: 6) {
                        Circle().fill(Palette.heat(t)).frame(width: 8, height: 8)
                        Text("\(Int(t.rounded()))°C").font(.system(size: 15, weight: .medium))
                    }
                }
            }
            Spacer()
            Face(mood: mood)
                .frame(width: 92, height: 92)
                .accessibilityHidden(true)
        }
    }
}

struct Meter: View {
    let name: String
    let value: String
    let fill: Double
    let warns: Bool

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(name).fontWeight(.medium).lineLimit(1)
                Spacer()
                Text(value).foregroundStyle(warns ? AnyShapeStyle(Palette.alert) : AnyShapeStyle(Palette.quiet))
            }
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.10))
                    Capsule().fill(warns ? Palette.alert : .primary.opacity(0.55))
                        .frame(width: box.size.width * min(max(fill, 0), 1))
                }
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A soft fill rather than a second layer of glass, which would blur into the panel.
struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(.primary.opacity(configuration.isPressed ? 0.20 : 0.10), in: .capsule)
            .contentShape(.capsule)
    }
}

/// Download grows up from the middle line, upload grows down.
struct NetworkSection: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(monitor.network.title).fontWeight(.medium).lineLimit(1)
                if monitor.network.needsPermission, monitor.canAskForNetworkName {
                    Button("Show name") { monitor.askForNetworkName() }
                        .buttonStyle(QuietButton())
                        .help("macOS needs Location permission to reveal the Wi-Fi name")
                }
                Spacer()
                Button(speedLabel) { monitor.testSpeed() }
                    .buttonStyle(QuietButton())
                    .disabled(monitor.speedState == .running)
                    .help("Measures your connection with Apple's networkQuality. Uses data for several seconds.")
            }
            HStack(spacing: 14) {
                Canvas { context, size in
                    let history = monitor.history
                    let middle = size.height / 2
                    let peak = max(history.map { max($0.down, $0.up) }.max() ?? 0, 50_000)
                    let slot = size.width / CGFloat(Monitor.historyLength)
                    context.fill(Path(CGRect(x: 0, y: middle - 0.5, width: size.width, height: 1)), with: .color(.primary.opacity(0.15)))
                    for (i, sample) in history.enumerated() {
                        let x = CGFloat(i + Monitor.historyLength - history.count) * slot
                        // Square root keeps light traffic visible next to a big download.
                        let down = (middle - 1) * (sample.down / peak).squareRoot()
                        let up = (middle - 1) * (sample.up / peak).squareRoot()
                        context.fill(Path(CGRect(x: x, y: middle - 1 - down, width: slot - 1, height: down)), with: .color(Palette.teal))
                        context.fill(Path(CGRect(x: x, y: middle + 1, width: slot - 1, height: up)), with: .color(Palette.amber))
                    }
                }
                .frame(height: 40)
                .accessibilityLabel("Network traffic over the last two minutes")
                VStack(alignment: .leading, spacing: 5) {
                    rate("arrow.down", Palette.teal, monitor.history.last?.down)
                    rate("arrow.up", Palette.amber, monitor.history.last?.up)
                }
                .frame(width: 86, alignment: .leading)
            }
        }
    }

    private var speedLabel: String {
        switch monitor.speedState {
        case .running: "Testing…"
        case .failed: "Test failed, retry"
        case .idle: monitor.speed.map { "\(megabits($0.down)) down, \(megabits($0.up)) up Mbps" } ?? "Test speed"
        }
    }

    private func megabits(_ bps: Double) -> Int { Int((bps / 1_000_000).rounded()) }

    private func rate(_ icon: String, _ color: Color, _ bytes: Double?) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
            Text(bytes.map { $0 >= 1_000_000 ? String(format: "%.1f MB/s", $0 / 1_000_000) : "\(Int($0 / 1000)) KB/s" } ?? "–")
        }
    }
}

struct DeviceList: View {
    let devices: [Device]

    var body: some View {
        VStack(spacing: 7) {
            ForEach(devices.prefix(5)) { device in
                HStack(spacing: 8) {
                    Image(systemName: icon(device.kind)).foregroundStyle(Palette.quiet).frame(width: 16)
                    Text(device.name).lineLimit(1)
                    Spacer()
                    if let battery = device.battery {
                        Text("\(battery)%").foregroundStyle(battery <= 15 ? AnyShapeStyle(Palette.alert) : AnyShapeStyle(Palette.quiet))
                    }
                }
            }
        }
    }

    private func icon(_ kind: String) -> String {
        switch kind.lowercased() {
        case let k where k.contains("mouse"): "computermouse"
        case let k where k.contains("keyboard"): "keyboard"
        case let k where k.contains("head"): "headphones"
        case let k where k.contains("speaker"): "hifispeaker"
        case let k where k.contains("phone"): "iphone"
        default: "dot.radiowaves.left.and.right"
        }
    }
}

struct SecurityLine: View {
    let security: Security?

    var body: some View {
        let off = security?.checks.filter { !$0.on }.map(\.name) ?? []
        HStack(spacing: 8) {
            Image(systemName: off.isEmpty ? "checkmark.shield" : "exclamationmark.shield.fill")
                .foregroundStyle(off.isEmpty ? AnyShapeStyle(Palette.quiet) : AnyShapeStyle(Palette.alert))
                .frame(width: 16)
            Text(security == nil ? "Checking macOS security…"
                 : off.isEmpty ? "macOS security is on" : "Off: " + off.joined(separator: ", "))
        }
        .help((security?.checks.map { "\($0.name): \($0.on ? "on" : "off")" } ?? []).joined(separator: "\n")
              + (security?.definitions.map { "\n" + $0 } ?? ""))
    }
}

struct SettingsMenu: View {
    let monitor: Monitor

    var body: some View {
        Menu {
            Toggle("Open at Login", isOn: Binding(get: { monitor.opensAtLogin }, set: { monitor.setOpensAtLogin($0) }))
            Divider()
            Button("Quit Mac Overview") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 15)).foregroundStyle(Palette.quiet)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Settings")
    }
}
