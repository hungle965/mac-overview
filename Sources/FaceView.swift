import AppKit
import SwiftUI

/// Shows a mood's face with a looping movement. Core Animation plays the loop outside this app's process,
/// so the app only does work when the mood changes.
final class FaceView: NSView {
    var mood: Mood? { didSet { if mood != oldValue { rebuild() } } }
    private let face = CALayer()
    private var drops: [CALayer] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        face.anchorPoint = CGPoint(x: 0.5, y: 0)  // feet stay planted
        face.contentsGravity = .resizeAspect
        face.minificationFilter = .trilinear
        layer?.addSublayer(face)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }  // clicks belong to whatever is underneath
    override func layout() { super.layout(); rebuild() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); rebuild() }

    private func rebuild() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        face.removeAllAnimations()
        drops.forEach { $0.removeFromSuperlayer() }
        drops = []
        guard let mood, let picture = mood.picture, bounds.height > 0 else { face.contents = nil; return }

        let scale = min(bounds.width / picture.size.width, bounds.height / picture.size.height)
        let size = CGSize(width: picture.size.width * scale, height: picture.size.height * scale)
        face.contents = picture.frames[0]
        face.bounds = CGRect(origin: .zero, size: size)
        face.position = CGPoint(x: bounds.midX, y: 0)
        guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        if picture.frames.count > 1 { return play(picture) }  // it brings its own movement
        let unit = size.height
        switch mood {
        case .chill:  // slow breathing
            loop("transform.scale.y", [1, 1.06, 1], every: 3.2)
        case .light:  // nodding along while writing
            loop("transform.rotation.z", [0, 0.07, 0, 0.05, 0, 0], every: 1.8)
        case .busy:  // scheming sway
            loop("transform.rotation.z", [-0.06, 0.06, -0.06], every: 1.5)
        case .hard:  // unsteady, sweating
            loop("transform.translation.x", [0, -0.03, 0.03, -0.02, 0.02, 0].map { $0 * unit }, every: 0.9)
            addDrop(from: CGPoint(x: 0.16, y: 0.72), to: 0.22, size: 0.17, every: 1.2, delay: 0)
            addDrop(from: CGPoint(x: 0.32, y: 0.60), to: 0.14, size: 0.13, every: 1.2, delay: 0.6)
        case .overloaded:  // shaking, streaming tears
            loop("transform.translation.x", [0, -0.05, 0.05, -0.05, 0.05, 0].map { $0 * unit }, every: 0.32)
            loop("transform.scale.y", [1, 1.05, 0.97, 1], every: 0.64)
            addDrop(from: CGPoint(x: 0.31, y: 0.50), to: 0.05, size: 0.17, every: 0.7, delay: 0)
            addDrop(from: CGPoint(x: 0.73, y: 0.50), to: 0.05, size: 0.17, every: 0.7, delay: 0.35)
        }
    }

    private func play(_ picture: Picture) {
        let total = picture.delays.reduce(0, +)
        var elapsed = 0.0
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.calculationMode = .discrete
        animation.values = picture.frames
        // Discrete timing takes the start of every frame plus the end of the last.
        animation.keyTimes = picture.delays.map { delay in defer { elapsed += delay }; return NSNumber(value: elapsed / total) } + [1]
        face.add(endless(animation, total), forKey: "contents")
    }

    private func loop(_ keyPath: String, _ values: [CGFloat], every duration: Double) {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.calculationMode = .cubic
        face.add(endless(animation, duration), forKey: keyPath)
    }

    /// A drop that slides down the face. Positions are fractions of the picture, from its bottom left.
    private func addDrop(from start: CGPoint, to end: CGFloat, size: CGFloat, every duration: Double, delay: Double) {
        let box = face.bounds.size, side = box.height * size
        let drop = CAShapeLayer(), path = CGMutablePath()
        path.move(to: CGPoint(x: side * 0.5, y: side * 1.3))
        path.addQuadCurve(to: CGPoint(x: side * 0.15, y: side * 0.45), control: CGPoint(x: side * 0.35, y: side * 0.9))
        path.addArc(center: CGPoint(x: side * 0.5, y: side * 0.4), radius: side * 0.36, startAngle: .pi, endAngle: 0, clockwise: false)
        path.addQuadCurve(to: CGPoint(x: side * 0.5, y: side * 1.3), control: CGPoint(x: side * 0.65, y: side * 0.9))
        drop.path = path
        drop.fillColor = CGColor(srgbRed: 0.45, green: 0.85, blue: 1, alpha: 1)
        drop.strokeColor = CGColor(srgbRed: 0.05, green: 0.35, blue: 0.65, alpha: 1)
        drop.lineWidth = side * 0.09
        drop.bounds = CGRect(x: 0, y: 0, width: side, height: side * 1.3)
        drop.position = CGPoint(x: box.width * start.x, y: box.height * start.y)
        drop.opacity = 0
        face.addSublayer(drop)
        drops.append(drop)

        let fall = CABasicAnimation(keyPath: "position.y")
        fall.fromValue = box.height * start.y
        fall.toValue = box.height * end
        fall.timingFunction = CAMediaTimingFunction(name: .easeIn)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.15, 0.8, 1]
        let group = CAAnimationGroup()
        group.animations = [fall, fade]
        group.timeOffset = delay
        drop.add(endless(group, duration), forKey: "drop")
    }

    private func endless(_ animation: CAAnimation, _ duration: Double) -> CAAnimation {
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 24, preferred: 15)  // plenty at this size
        return animation
    }
}

/// The animated face for SwiftUI.
struct Face: NSViewRepresentable {
    let mood: Mood
    func makeNSView(context: Context) -> FaceView { FaceView() }
    func updateNSView(_ view: FaceView, context: Context) { view.mood = mood }
}
