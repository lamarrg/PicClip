import CoreGraphics
import ImageIO
import Foundation

// Helpers for forwarding EXIF/TIFF/GPS metadata into exports. No UI imports.
enum MetadataCarrier {

    /// Removes the metadata that no longer describes the edited pixels: the EXIF orientation
    /// (baked into the pixels on load — see `ImageProcessor.applyOrientation`) and the stored
    /// pixel dimensions (wrong after any crop/resize). Without stripping the orientation an
    /// EXIF-aware viewer would re-apply the source rotation to the already-upright export,
    /// rotating it incorrectly. The remaining EXIF/TIFF/GPS/IPTC fields are carried as-is.
    static func sanitizedForExport(_ metadata: [String: Any]) -> [String: Any] {
        var meta = metadata
        meta[kCGImagePropertyOrientation as String] = nil
        if var tiff = meta[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = nil
            meta[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        if var exif = meta[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif[kCGImagePropertyExifPixelXDimension as String] = nil
            exif[kCGImagePropertyExifPixelYDimension as String] = nil
            meta[kCGImagePropertyExifDictionary as String] = exif
        }
        return meta
    }
}
