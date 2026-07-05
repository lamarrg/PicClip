import AppKit
import CoreGraphics

// Mask the full-bleed 1024x1024 artwork into the macOS Big Sur icon grid:
// an 824x824 rounded rect (corner radius ~185.4) centered on a transparent
// 1024x1024 canvas. macOS does NOT auto-mask app icons (iOS does), so the
// icon file itself must carry the shape.
let args = CommandLine.arguments
guard args.count == 3 else { fatalError("usage: mask_icon <in.png> <out.png>") }

guard let src = NSImage(contentsOfFile: args[1]),
      let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("couldn't load \(args[1])")
}

let size = 1024
guard let ctx = CGContext(data: nil, width: size, height: size,
                          bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("context")
}

let shape = CGRect(x: 100, y: 100, width: 824, height: 824)
let path = CGPath(roundedRect: shape, cornerWidth: 185.4, cornerHeight: 185.4, transform: nil)
ctx.addPath(path)
ctx.clip()
ctx.interpolationQuality = .high
ctx.draw(cg, in: shape)

guard let out = ctx.makeImage() else { fatalError("render") }
let rep = NSBitmapImageRep(cgImage: out)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("encode") }
try! png.write(to: URL(fileURLWithPath: args[2]))
print("wrote \(args[2])")
