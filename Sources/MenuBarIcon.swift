import AppKit
import SwiftUI

extension Mark {
    /// Bars are coloured by temperature like the panel's graph, so this is not a template image.
    /// macOS redraws it for each appearance, and the shades are picked at that moment.
    static func menuBarImage(heights: [CGFloat], colors: [Color]) -> NSImage {
        let image = NSImage(size: NSSize(width: grid / 2, height: grid / 2), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: rect, heights: heights,
                 bars: colors.map { NSColor($0).cgColor },
                 track: CGColor(gray: NSAppearance.currentDrawing().isDark ? 1 : 0, alpha: 0.28))
            return true
        }
        image.accessibilityDescription = "Mac Overview"
        return image
    }
}
