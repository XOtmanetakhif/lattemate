// Draws the 🧋 app icon as a 1024px PNG. Sources/LatteMate.icns is built from it:
//   swift make-icon.swift icon.png
//   mkdir LatteMate.iconset
//   for s in 16 32 128 256 512; do
//     sips -z $s $s icon.png --out LatteMate.iconset/icon_${s}x${s}.png
//     sips -z $((s*2)) $((s*2)) icon.png --out LatteMate.iconset/icon_${s}x${s}@2x.png
//   done
//   iconutil -c icns LatteMate.iconset -o Sources/LatteMate.icns
import AppKit

let size = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Cream rounded tile on the standard macOS icon grid, emoji centered on it.
NSColor(red: 0.98, green: 0.94, blue: 0.87, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
let emoji = NSAttributedString(string: "🧋", attributes: [.font: NSFont.systemFont(ofSize: 560)])
let bounds = emoji.size()
emoji.draw(at: NSPoint(x: (CGFloat(size) - bounds.width) / 2, y: (CGFloat(size) - bounds.height) / 2))

NSGraphicsContext.current?.flushGraphics()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
