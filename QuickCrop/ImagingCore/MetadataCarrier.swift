import CoreGraphics
import ImageIO
import Foundation

// Helpers for reading and forwarding EXIF/TIFF/GPS metadata. No UI imports.
enum MetadataCarrier {

    static func readMetadata(from url: URL) -> [String: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props  = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        else { return [:] }
        return props
    }

    /// Build a destination properties dict that carries source metadata.
    static func destinationProperties(
        from sourceMetadata: [String: Any],
        format: ExportFormat,
        quality: Double = 0.85
    ) -> [CFString: Any] {
        var props: [CFString: Any] = [:]
        let keys: [CFString] = [
            kCGImagePropertyExifDictionary,
            kCGImagePropertyTIFFDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyIPTCDictionary,
        ]
        for key in keys {
            if let val = sourceMetadata[key as String] { props[key] = val }
        }
        if format == .jpeg {
            props[kCGImageDestinationLossyCompressionQuality] = quality
        }
        return props
    }
}
