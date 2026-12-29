import CoreLocation
import Foundation
import Observation
import ServiceManagement

/// One moment of the graphs. Network rates are bytes per second.
struct Sample { var load: Double; var temperature: Double?; var down: Double; var up: Double }

/// CPU and network are sampled all the time so the graphs have history when the panel opens.
/// Everything else is only read while the panel is open.
@MainActor @Observable
final class Monitor {
    static let historyLength = 60

    var history: [Sample] = []
    var mood = Mood.chill
    var disk: Int64?
    var memory: Int64?
    var battery: Battery?
    var network = (title: "Network", isWiFi: true, needsPermission: false)
    var devices: [Device]?
    var security: Security?
    var speed: Speed?
    var speedState = SpeedState.idle
    enum SpeedState { case idle, running, failed }

    let diskName = Sensors.diskName()
    let diskTotal = Sensors.diskTotal()
    let memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)
    let chip = Sensors.chipName()

    /// Called after each new CPU and network sample.
    @ObservationIgnored var onSample: () -> Void = {}
    @ObservationIgnored private let temperature = TemperatureSensor()
    @ObservationIgnored private var cpu = CPUMeter()
    @ObservationIgnored private var net = NetworkMeter()
    @ObservationIgnored private let location = CLLocationManager()
    @ObservationIgnored private var details: Task<Void, Never>?

    init(sampleInterval: Duration = .seconds(2)) {
        Task { [weak self] in
            while let self {
                self.sample()
                try? await Task.sleep(for: sampleInterval)
            }
        }
    }

    func panelOpened() {
        details?.cancel()
        details = Task {
            async let fast: Void = readFastDetails()
            async let slow: Void = readSlowDetails()
            _ = await (fast, slow)
        }
    }

    func panelClosed() {
        details?.cancel()
        details = nil
    }

    private func sample() {
        // The first reading only sets the baseline that later ones are compared with.
        let load = cpu.read(), rate = net.read()
        guard let load, let rate else { return }
        history.append(Sample(load: load, temperature: temperature.read(), down: rate.down, up: rate.up))
        if history.count > Self.historyLength { history.removeFirst() }
        let newMood = Mood.next(after: mood, history: history)
        if newMood != mood { mood = newMood }
        onSample()
    }

    private func readFastDetails() async {
        while !Task.isCancelled {
            disk = Sensors.diskAvailable()
            memory = Sensors.memoryAvailable()
            battery = Sensors.battery()
            network = Sensors.network()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func readSlowDetails() async {
        while !Task.isCancelled {
            async let d = Task.detached { Sensors.devices() }.value
            async let s = Task.detached { Sensors.security() }.value
            (devices, security) = await (d, s)
            try? await Task.sleep(for: .seconds(30))
        }
    }

    func testSpeed() {
        guard speedState != .running else { return }
        speedState = .running
        Task {
            speed = await Task.detached { Sensors.speedTest() }.value
            speedState = speed == nil ? .failed : .idle
        }
    }

    var canAskForNetworkName: Bool { location.authorizationStatus == .notDetermined }
    func askForNetworkName() { location.requestWhenInUseAuthorization() }

    private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    func setOpensAtLogin(_ on: Bool) {
        try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Verdict

    var diskIsLow: Bool { isLow(disk, of: diskTotal) }
    var memoryIsLow: Bool { isLow(memory, of: memoryTotal) }
    var batteryIsLow: Bool { battery.map { !$0.plugged && $0.percent <= 15 } ?? false }

    private func isLow(_ free: Int64?, of total: Int64?) -> Bool {
        guard let free, let total else { return false }
        return free < total / 20
    }

    /// The most important thing to know right now, in a few words.
    var verdict: (text: String, isProblem: Bool) {
        if batteryIsLow { return ("Battery is low", true) }
        if let t = history.last?.temperature, t >= 95 { return ("Running very hot", true) }
        if diskIsLow { return ("Disk is almost full", true) }
        if memoryIsLow { return ("Memory is almost full", true) }
        if let off = security?.checks.first(where: { !$0.on }) { return ("\(off.name) is off", true) }
        switch mood {
        case .overloaded: return ("Working flat out", false)
        case .hard: return ("Working hard", false)
        default: return ("Running smoothly", false)
        }
    }
}
