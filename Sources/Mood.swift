import Foundation
import ImageIO

/// How hard the CPU is working, shown as a face when the app was built with a `Faces` folder.
/// Without all five pictures the app keeps its bars and graph.
enum Mood: String {
    case chill = "1-chill", light = "2-light", busy = "3-busy", hard = "4-hard", overloaded = "5-overloaded"

    private static let steps: [(from: Double, mood: Mood)] =
        [(0, .chill), (0.15, .light), (0.40, .busy), (0.65, .hard), (0.85, .overloaded)]
    private static let pictures: [Mood: Picture] = Dictionary(uniqueKeysWithValues: steps.compactMap { step in
        ["png", "gif", "webp"].lazy
            .compactMap { Bundle.main.url(forResource: step.mood.rawValue, withExtension: $0, subdirectory: "Faces") }
            .compactMap(Picture.init(url:)).first.map { (step.mood, $0) }
    })

    var picture: Picture? { Self.pictures.count == Self.steps.count ? Self.pictures[self] : nil }

    /// Looks at the last three samples, and needs a clear move past a limit before changing face,
    /// so it does not flicker between two.
    static func next(after current: Mood, history: [Sample]) -> Mood {
        let recent = history.suffix(3)
        guard !recent.isEmpty else { return current }
        if let t = recent.last?.temperature, t >= 90 { return .overloaded }
        let load = recent.map(\.load).reduce(0, +) / Double(recent.count)
        func mood(_ load: Double) -> Mood { steps.last { load >= $0.from }?.mood ?? .chill }
        let margin = 0.03
        return [mood(load - margin), mood(load + margin)].contains(current) ? current : mood(load)
    }
}

/// A still picture, or the frames of an animated one.
struct Picture {
    let frames: [CGImage]
    /// Seconds each frame stays on screen.
    let delays: [Double]
    var size: CGSize { CGSize(width: frames[0].width, height: frames[0].height) }

    init?(url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var frames: [CGImage] = [], delays: [Double] = []
        for i in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any] ?? [:]
            let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let webP = properties[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] ?? webP?[kCGImagePropertyWebPUnclampedDelayTime]
            frames.append(frame)
            delays.append(max(delay as? Double ?? 0.1, 0.02))
        }
        guard !frames.isEmpty else { return nil }
        self.frames = frames
        self.delays = delays
    }
}
