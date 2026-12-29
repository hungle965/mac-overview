import AppKit
import SwiftUI

extension Mark {
    /// Bars are coloured by temperature like the panel's graph, so this is not a template image.
    /// `leading` leaves blank space in front for the face.
    /// macOS redraws it for each appearance, and the shades are picked at that moment.
    static func menuBarImage(heights: [CGFloat], colors: [Color], leading: CGFloat = 0) -> NSImage {
        let gap: CGFloat = 2  // before the percentage
        let image = NSImage(size: NSSize(width: leading + grid / 2 + gap, height: grid / 2), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: CGRect(x: leading, y: rect.minY, width: grid / 2, height: grid / 2), heights: heights,
                 bars: colors.map { NSColor($0).cgColor },
                 track: CGColor(gray: NSAppearance.currentDrawing().isDark ? 1 : 0, alpha: 0.28))
            return true
        }
        image.accessibilityDescription = "Mac Overview"
        return image
    }
}
