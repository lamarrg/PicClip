import CoreGraphics
import Foundation
import CQuantPNG

/// The single seam for lossy (palette-quantized) "PNG-8" export. This is the ONLY file that touches
/// the `CQuantPNG` local package (which vendors libimagequant + libspng + a small C shim). It gives a
/// real quality/color-count dial — the earlier `pngquant.swift` wrapper exposed only libimagequant
/// "speed", so we replaced it with a direct shim.
///
/// Kept isolated so the feature stays cleanly removable:
///   1. delete this file,
///   2. remove the `CQuantPNG` package from `project.yml` (packages + the QuickCrop dependency) and
///      the `LocalPackages/CQuantPNG` directory,
///   3. remove the `.pngLossy` case from `ExportFormat` and its call sites (`AppModel.encodedExportData`
///      and `QualityPreviewImage.refresh`).
/// Nothing else in the codebase references `CQuantPNG`.
enum LossyPNGEncoder {

    enum LossyPNGError: LocalizedError {
        case pixelBufferCreationFailed
        case encodingFailed
        var errorDescription: String? {
            switch self {
            case .pixelBufferCreationFailed: return "Couldn't read the image pixels for PNG-8 encoding."
            case .encodingFailed:            return "Couldn't encode the indexed (PNG-8) image."
            }
        }
    }

    /// Quantize `image` to an 8-bit palette PNG. `quality` (0...1 — the shared export quality slider)
    /// maps to libimagequant's max quality and palette size: higher quality keeps more colors and
    /// less loss, lower quality means a smaller palette / smaller file.
    static func encode(_ image: CGImage, quality: Double) throws -> Data {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { throw LossyPNGError.pixelBufferCreationFailed }

        // Draw into a straight (un-premultiplied) sRGB RGBA8888 buffer — what libimagequant expects.
        let bytesPerRow = width * 4
        var rgba = [UInt8](repeating: 0, count: height * bytesPerRow)
        let drew = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { throw LossyPNGError.pixelBufferCreationFailed }

        // CGContext produces premultiplied alpha; libimagequant wants straight RGBA.
        var i = 0
        while i < rgba.count {
            let a = rgba[i + 3]
            if a > 0 && a < 255 {
                let af = Double(a)
                rgba[i]     = UInt8(min(255, Double(rgba[i])     * 255 / af))
                rgba[i + 1] = UInt8(min(255, Double(rgba[i + 1]) * 255 / af))
                rgba[i + 2] = UInt8(min(255, Double(rgba[i + 2]) * 255 / af))
            }
            i += 4
        }

        // Map the 0.1...1 quality slider to libimagequant controls. Min quality 0 so it never fails
        // to produce output; max quality and palette size both scale with the slider so the dial is
        // visible (lower = smaller palette / smaller file).
        let q = min(max(quality, 0), 1)
        let maxQuality = Int32(max(1, Int((q * 100).rounded())))
        let maxColors  = Int32(min(256, max(2, Int((q * 256).rounded()))))

        var outLen = 0
        let buffer: UnsafeMutablePointer<UInt8>? = rgba.withUnsafeBufferPointer { ptr in
            cquant_encode_png8(ptr.baseAddress, Int32(width), Int32(height),
                               0, maxQuality, maxColors, 4, &outLen)
        }
        guard let buffer, outLen > 0 else { throw LossyPNGError.encodingFailed }
        defer { cquant_free(buffer) }
        return Data(bytes: buffer, count: outLen)
    }
}
