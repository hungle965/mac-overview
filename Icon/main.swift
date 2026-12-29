// Draws the app icon. Run through Icon/make.sh.
// 16 and 32 pixel versions are left out on purpose: macOS cannot recognise the tile shape in them
// and puts them in a grey frame. Without them it scales down a larger one, which looks right.
import AppKit

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let teal = rgb(0.25, 0.80, 0.80), amber = rgb(1, 0.73, 0.30), red = rgb(1, 0.43, 0.35)

func icon(pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)  // Apple's macOS icon grid
    let shape = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186).cgPath

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(pixels) / 1024), blur: 24 * CGFloat(pixels) / 1024, color: rgb(0, 0, 0, 0.35))
    context.addPath(shape); context.setFillColor(rgb(0.05, 0.10, 0.13)); context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape); context.clip()
    let fill = CGGradient(colorsSpace: space, colors: [rgb(0.13, 0.25, 0.31), rgb(0.03, 0.07, 0.10)] as CFArray, locations: nil)!
    context.drawLinearGradient(fill, start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.minY), options: [])
    context.addPath(shape); context.setLineWidth(8); context.setStrokeColor(rgb(1, 1, 1, 0.14)); context.strokePath()
    context.restoreGState()

    let size: CGFloat = 560
    Mark.draw(in: context, rect: CGRect(x: 512 - size / 2, y: 512 - size / 2, width: size, height: size),
              bars: [teal, teal, red, amber, teal], track: rgb(1, 1, 1, 0.16))
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for (name, pixels) in [("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256),
                       ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try icon(pixels: pixels).write(to: folder.appendingPathComponent("icon_\(name).png"))
}
