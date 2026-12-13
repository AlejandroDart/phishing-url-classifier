import AppKit

let arguments = CommandLine.arguments
let icon = NSImage(contentsOfFile: arguments[1])!
let start = arguments[2] == "start"
let frame = NSRect(x: 0, y: 0, width: 1024, height: 1024)
let result = NSImage(size: frame.size, flipped: false) { _ in
    let tile = NSRect(x: 91, y: 96, width: 828, height: 828)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: tile, xRadius: 177, yRadius: 177).addClip()
    icon.draw(in: tile)
    NSGraphicsContext.restoreGraphicsState()

    let badge = NSRect(x: 640, y: 84, width: 288, height: 288)
    NSColor(srgbRed: 0.025, green: 0.09, blue: 0.15, alpha: 1).setFill()
    NSBezierPath(ovalIn: badge.insetBy(dx: -16, dy: -16)).fill()
    let color = start
        ? NSColor(srgbRed: 0.11, green: 0.87, blue: 0.71, alpha: 1)
        : NSColor(srgbRed: 0.99, green: 0.37, blue: 0.43, alpha: 1)
    color.setFill()
    NSBezierPath(ovalIn: badge).fill()

    NSColor(srgbRed: 0.025, green: 0.09, blue: 0.15, alpha: 1).setFill()
    if start {
        let play = NSBezierPath()
        play.move(to: NSPoint(x: 747, y: 166))
        play.line(to: NSPoint(x: 857, y: 228))
        play.line(to: NSPoint(x: 747, y: 290))
        play.close()
        play.fill()
    } else {
        let stop = NSRect(x: 727, y: 171, width: 114, height: 114)
        NSBezierPath(roundedRect: stop, xRadius: 15, yRadius: 15).fill()
    }
    return true
}
let cgImage = result.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: arguments[3]))
