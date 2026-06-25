import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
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

    /// Serializes the EXIF/TIFF/GPS/IPTC metadata into a raw TIFF-structured EXIF blob — the payload
    /// a WebP "EXIF" chunk (or a JPEG APP1 segment) carries. ImageIO has no direct "give me the EXIF
    /// bytes" call, so we round-trip through an in-memory JPEG: write `image` with the metadata as
    /// destination properties, then pull the APP1 segment's payload back out of the encoded bytes.
    /// Returns `nil` when there's no usable metadata or the encoder emitted no APP1 segment, so the
    /// caller can fall back to a bare (metadata-free) export.
    static func exifBlob(from metadata: [String: Any], image: CGImage) -> Data? {
        let metaKeys: [CFString] = [
            kCGImagePropertyExifDictionary,
            kCGImagePropertyTIFFDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyIPTCDictionary,
        ]
        var props: [CFString: Any] = [:]
        for key in metaKeys {
            if let val = metadata[key as String] { props[key] = val }
        }
        guard !props.isEmpty else { return nil }

        let jpegData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            jpegData as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1, nil
        ) else { return nil }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }

        return app1ExifPayload(in: jpegData as Data)
    }

    /// Scans a JPEG byte stream for the first APP1 EXIF segment and returns its payload.
    /// JPEG marker structure: each segment is `0xFF <marker>` then a 2-byte big-endian length
    /// (which includes the 2 length bytes). An EXIF APP1 segment has marker `0xE1` and its payload
    /// begins with the 6-byte identifier `"Exif\0\0"`; we return everything after that identifier —
    /// i.e. the raw TIFF block (byte-order marker + IFDs), which is exactly what a WebP EXIF chunk
    /// stores. Returns `nil` if no EXIF APP1 segment is present. Deterministic byte parse, not a guess.
    private static func app1ExifPayload(in jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        guard bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil } // SOI
        let exifID: [UInt8] = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00] // "Exif\0\0"

        var i = 2
        while i + 4 <= bytes.count {
            guard bytes[i] == 0xFF else { return nil } // not aligned on a marker — give up
            let marker = bytes[i + 1]
            // Standalone markers (no length/payload): RSTn (0xD0–0xD7) and TEM (0x01).
            if (0xD0...0xD7).contains(marker) || marker == 0x01 { i += 2; continue }
            // SOS (0xDA) starts entropy-coded scan data; EXIF (if any) precedes it.
            if marker == 0xDA { return nil }

            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3]) // includes the 2 length bytes
            guard length >= 2, i + 2 + length <= bytes.count else { return nil }

            if marker == 0xE1 {
                let payloadStart = i + 4
                let payloadEnd   = i + 2 + length
                if payloadEnd - payloadStart >= exifID.count,
                   Array(bytes[payloadStart..<payloadStart + exifID.count]) == exifID {
                    return Data(bytes[(payloadStart + exifID.count)..<payloadEnd])
                }
            }
            i += 2 + length
        }
        return nil
    }
}
