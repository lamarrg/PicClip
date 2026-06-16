import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation

enum ExportError: Error {
    case destinationCreationFailed
    case finalizationFailed
}

enum ImageExporter {

    /// Encode a CGImage to the specified format.
    static func encode(
        _ image: CGImage,
        format: ExportFormat,
        quality: Double = 0.85,
        metadata: [String: Any] = [:]
    ) throws -> Data {
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            utTypeIdentifier(for: format) as CFString,
            1, nil
        ) else { throw ExportError.destinationCreationFailed }

        var props: [CFString: Any] = [:]
        if format == .jpeg {
            props[kCGImageDestinationLossyCompressionQuality] = quality
        }
        let metaKeys: [CFString] = [
            kCGImagePropertyExifDictionary,
            kCGImagePropertyTIFFDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyIPTCDictionary,
        ]
        for key in metaKeys {
            if let val = metadata[key as String] { props[key] = val }
        }

        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ExportError.finalizationFailed }
        return mutableData as Data
    }

    /// Binary-search the highest JPEG quality whose encoded size ≤ targetBytes.
    static func encodeJPEGToTargetSize(
        _ image: CGImage,
        targetBytes: Int,
        metadata: [String: Any] = [:]
    ) throws -> Data {
        var lo: Double = 0.0
        var hi: Double = 1.0
        var best: Data?

        for _ in 0..<20 {
            let mid  = (lo + hi) / 2
            let data = try encode(image, format: .jpeg, quality: mid, metadata: metadata)
            if data.count <= targetBytes {
                best = data
                lo   = mid
            } else {
                hi   = mid
            }
            if hi - lo < 0.005 { break }
        }

        if let result = best { return result }
        return try encode(image, format: .jpeg, quality: 0.01, metadata: metadata)
    }

    private static func utTypeIdentifier(for format: ExportFormat) -> String {
        switch format {
        case .jpeg: return UTType.jpeg.identifier
        case .png:  return UTType.png.identifier
        case .tiff: return UTType.tiff.identifier
        case .gif:  return UTType.gif.identifier
        }
    }
}
