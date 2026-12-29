import AppKit

/// The app's mark: the panel's CPU bars seen through a round window.
/// Measured on a 33-unit grid (bars 5, gaps 2) so it lands on whole pixels in a Retina menu bar.
enum Mark {
    static let grid: CGFloat = 33
    static let barCount = 5
    private static let logoHeights: [CGFloat] = [13, 19, 28, 22, 15]

    static func draw(in context: CGContext, rect: CGRect, heights: [CGFloat] = logoHeights, bars: [CGColor], track: CGColor) {
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / grid, y: rect.height / grid)
        context.addEllipse(in: CGRect(x: 0, y: 0, width: grid, height: grid))
        context.clip()
        for (i, height) in heights.enumerated() {
            let x = CGFloat(i) * 7
            context.setFillColor(track)
            context.fill(CGRect(x: x, y: height + 1, width: 5, height: grid - height - 1))
            context.setFillColor(bars[i % bars.count])
            context.fill(CGRect(x: x, y: 0, width: 5, height: height))
        }
    }

    /// Bar heights for CPU loads from 0 to 1, oldest first. The circle hides the ends of the outer bars,
    /// so each load is measured along the part of its bar that shows.
    static func heights(for loads: [Double]) -> [CGFloat] {
        let recent = Array(repeating: 0, count: max(0, barCount - loads.count)) + loads.suffix(barCount)
        return recent.enumerated().map { i, load in
            if load > 0.97 { return grid }
            let radius = grid / 2, fromCenter = CGFloat(i) * 7 + 2.5 - radius
            let half = (radius * radius - fromCenter * fromCenter).squareRoot()
            let visible = max(0.12, min(load, 1))  // an idle bar still shows a sliver
            return (radius - half + 2 * half * visible).rounded()
        }
    }
}
