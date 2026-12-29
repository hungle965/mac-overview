import ServiceManagement
import ServiceManagement
import SwiftUI

@main
@MainActor
enum Main {
    static func main() {
        // `MacOverview --snapshot out.png` renders the panel to a file, for checking the design.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.write(to: args[i + 1])
        }
        // `MacOverview --open-at-login on|off` does the same as the menu item, then reports the result.
        if let i = args.firstIndex(of: "--open-at-login"), i + 1 < args.count {
            let monitor = Monitor()
            monitor.setOpensAtLogin(args[i + 1] == "on")
            print("Open at Login:", monitor.opensAtLogin ? "on" : "off", "(status \(SMAppService.mainApp.status.rawValue))")
            exit(0)
        }
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }
}

/// A borderless window that can take key presses without pulling focus from the app in use.
final class FloatingPanel: NSPanel {
    var onEscape: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = Monitor()
    private let panel = FloatingPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let glass = NSGlassEffectView()
    private let shadowRoom: CGFloat = 30  // transparent border, so the window does not clip the glass's shadow
    private var statusItem: NSStatusItem!
    private var iconState: IconState?
    private let faceView = FaceView()
    private let faceSize = CGSize(width: 26, height: 22)
    private var outsideClicks: Any?
    private var closedAt = ContinuousClock.now - .seconds(1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        updateIcon()
        monitor.onSample = { [weak self] in self?.updateIcon() }
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        statusItem.button?.sendAction(on: .leftMouseDown)

        let content = PanelView(monitor: monitor).fixedSize().onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.place(size)
        }
        glass.cornerRadius = 26
        glass.tintColor = Palette.glassTint
        glass.contentView = NSHostingView(rootView: content)
        let container = NSView()
        container.addSubview(glass)
        glass.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: container.topAnchor, constant: shadowRoom),
            glass.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -shadowRoom),
            glass.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: shadowRoom),
            glass.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -shadowRoom),
        ])
        panel.contentView = container
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false  // the window shadow is square; the glass draws its own edge
        panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onEscape = { [weak self] in self?.close() }
    }

    private struct IconState: Equatable { var heights: [CGFloat]; var colors: [Color]; var isDark: Bool }

    /// The CPU's mood as a moving face if there are faces, its last five samples (ten seconds) as bars, and its load.
    private func updateIcon() {
        guard let button = statusItem.button else { return }
        if let load = monitor.history.last?.load {
            // A figure space keeps the width steady between one and two digits.
            let percent = Int((load * 100).rounded())
            let title = (percent < 10 ? "\u{2007}" : "") + "\(percent)%"
            if button.title != title { button.title = title }
        }
        let recent = monitor.history.suffix(Mark.barCount)
        let missing = [Color](repeating: Palette.heat(recent.first?.temperature), count: Mark.barCount - recent.count)
        let state = IconState(heights: Mark.heights(for: recent.map(\.load)),
                              colors: missing + recent.map { Palette.heat($0.temperature) },
                              isDark: button.effectiveAppearance.isDark)
        let hasFace = monitor.mood.picture != nil
        if state != iconState {
            iconState = state
            button.image = Mark.menuBarImage(heights: state.heights, colors: state.colors, leading: hasFace ? faceSize.width + 5 : 0)
        }
        guard hasFace else { return }
        // The face sits in the blank space at the front of the image.
        if faceView.superview == nil { button.addSubview(faceView) }
        let image = button.cell?.imageRect(forBounds: button.bounds) ?? .zero
        let spot = CGRect(x: image.minX, y: button.bounds.midY - faceSize.height / 2, width: faceSize.width, height: faceSize.height)
        if faceView.frame != spot { faceView.frame = spot }
        faceView.mood = monitor.mood
    }

    @objc private func toggle() {
        if panel.isVisible { return close() }
        // The same click that dismissed the panel must not reopen it.
        if closedAt.duration(to: .now) < .milliseconds(250) { return }
        monitor.panelOpened()
        place(glass.fittingSize)
        panel.makeKeyAndOrderFront(nil)
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        closedAt = .now
        monitor.panelClosed()
    }

    /// Hangs the panel under the menu bar icon, kept on screen, growing downward.
    private func place(_ size: CGSize) {
        guard let icon = statusItem.button?.window, let screen = icon.screen ?? .main, size.width > 0 else { return }
        let x = min(max(icon.frame.midX - size.width / 2, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - size.width - 8)
        let visible = CGRect(x: x, y: icon.frame.minY - 6 - size.height, width: size.width, height: size.height)
        panel.setFrame(visible.insetBy(dx: -shadowRoom, dy: -shadowRoom), display: true)
    }
}

@MainActor
enum Snapshot {
    static func write(to path: String) {
        let monitor = Monitor(sampleInterval: .milliseconds(100))
        monitor.panelOpened()
        RunLoop.main.run(until: .now + 7)
        let both = HStack(spacing: 0) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                PanelView(monitor: monitor)
                    .background(scheme == .dark ? Color(white: 0.15) : Color(white: 0.96))
                    .environment(\.colorScheme, scheme)
            }
        }
        let renderer = ImageRenderer(content: both)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? png.write(to: URL(fileURLWithPath: path))) != nil else { exit(1) }
        exit(0)
    }
}
