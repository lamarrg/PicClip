import AppKit
import CoreGraphics

// Background artwork for the release DMG's Finder window: a light canvas with an
// arrow between the app icon slot and the Applications alias slot, plus a short
// install instruction. Coordinates here must match the --icon / --app-drop-link
// positions passed to create-dmg in notarize.sh.

let width = 660
let height = 400

guard let ctx = CGContext(data: nil, width: width, height: height,
                          bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("context")
}

let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
NSGraphicsContext.current = nsContext

// Background fill.
NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
CGRect(x: 0, y: 0, width: width, height: height).fill()

// Arrow between the icon slot (180,170) and the Applications-alias slot (480,170).
// CGContext's default origin is bottom-left; Finder's icon-position y is measured
// top-down, so an icon at "y=170 from the top" sits at height-170 in this bottom-up
// canvas.
let iconCenterY = CGFloat(height - 170)
let arrowY = iconCenterY
let arrowStartX: CGFloat = 265
let arrowEndX: CGFloat = 395
let arrowColor = NSColor(calibratedWhite: 0.55, alpha: 1)

arrowColor.setStroke()
arrowColor.setFill()

let shaftPath = NSBezierPath()
shaftPath.lineWidth = 6
shaftPath.lineCapStyle = .round
shaftPath.move(to: NSPoint(x: arrowStartX, y: arrowY))
shaftPath.line(to: NSPoint(x: arrowEndX - 14, y: arrowY))
shaftPath.stroke()

let headPath = NSBezierPath()
headPath.move(to: NSPoint(x: arrowEndX - 22, y: arrowY + 16))
headPath.line(to: NSPoint(x: arrowEndX, y: arrowY))
headPath.line(to: NSPoint(x: arrowEndX - 22, y: arrowY - 16))
headPath.close()
headPath.fill()

// Install instruction, centered under the icon row.
let text = "Drag PicClip to Applications to install"
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 15, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.35, alpha: 1),
    .paragraphStyle: paragraph,
]
let attributed = NSAttributedString(string: text, attributes: attrs)
let textRect = CGRect(x: 0, y: CGFloat(height - 170) - 140, width: CGFloat(width), height: 24)
attributed.draw(in: textRect)

NSGraphicsContext.current = nil

guard let out = ctx.makeImage() else { fatalError("render") }
let rep = NSBitmapImageRep(cgImage: out)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("encode") }
let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Art/dmg-background.png"
try! png.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
