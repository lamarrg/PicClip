import AppKit
import CoreGraphics
import Foundation
import pngquant

/// The single seam for lossy (palette-quantized) "PNG-8" export. This is the ONLY file in the app
/// that touches the third-party `pngquant` package (an LGPL libimagequant + libspng wrapper — the
/// one macOS package that both quantizes an image to ≤256 colors AND writes a real indexed PNG).
/// Its public API is `NSImage`-based, so — unlike the JPEG/PNG/TIFF/GIF/WebP/AVIF encoders, which
/// live in the UI-free `ImagingCore` — this encoder must sit in the AppKit layer.
///
/// Kept deliberately tiny and isolated so the feature can be removed cleanly if needed:
///   1. delete this file,
///   2. drop the `pngquant` package from `project.yml` (packages + the QuickCrop dependency),
///   3. remove the `.pngLossy` case from `ExportFormat` and its two call sites
///      (`AppModel.encodedExportData` and `QualityPreviewImage.refresh`).
/// Nothing else in the codebase references `pngquant`.
enum LossyPNGEncoder {

    enum LossyPNGError: LocalizedError {
        case encodingFailed
        var errorDescription: String? { "Couldn't encode the indexed (PNG-8) image." }
    }

    /// Quantize `image` to an 8-bit palette PNG and return the encoded bytes. `speed` is
    /// libimagequant's speed/quality tradeoff (1 = slowest/best … 10 = fastest); 4 is the library
    /// default and a good balance. Quantization to ≤256 colors is automatic — the wrapper's API
    /// exposes no finer quality dial, which is why PNG-8 has no quality slider (see decisions.md).
    static func encode(_ image: CGImage, speed: Int = 4) throws -> Data {
        let nsImage = NSImage(cgImage: image,
                              size: NSSize(width: image.width, height: image.height))
        do {
            return try nsImage.pngQuantData(speed: speed)
        } catch {
            throw LossyPNGError.encodingFailed
        }
    }
}
