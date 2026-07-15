import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation
import libwebp

enum ExportError: Error {
    case destinationCreationFailed
    case finalizationFailed
    case pixelBufferCreationFailed
    case webpEncodingFailed
    case targetSizeUnreachable
}

extension ExportError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .destinationCreationFailed: return "Couldn't create the image destination."
        case .finalizationFailed:        return "Couldn't finalize the encoded image."
        case .pixelBufferCreationFailed: return "Couldn't create the pixel buffer for encoding."
        case .webpEncodingFailed:        return "WebP encoding failed."
        case .targetSizeUnreachable:
            return "Can't reach that file size even at minimum quality — try a larger size or smaller dimensions."
        }
    }
}

enum ImageExporter {

    /// Encode a CGImage to the specified format.
    static func encode(
        _ image: CGImage,
        format: ExportFormat,
        quality: Double = 0.85,
        metadata: [String: Any] = [:]
    ) throws -> Data {
        if format == .webp {
            return try encodeWebP(image, quality: quality, metadata: metadata)
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            format.utType.identifier as CFString,
            1, nil
        ) else { throw ExportError.destinationCreationFailed }

        var props: [CFString: Any] = [:]
        if format == .jpeg || format == .avif {
            // ImageIO's AVIF encoder fails to finalize at *exactly* quality 1.0 (it can't satisfy
            // that near-lossless request and returns false), so cap AVIF just below — visually
            // identical, and it encodes. JPEG is fine across the full 0...1 range.
            props[kCGImageDestinationLossyCompressionQuality] = (format == .avif) ? min(quality, 0.99) : quality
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
        // Even the search's lowest quality overshot the target. Try the absolute minimum, and
        // only return it if it actually fits — otherwise the request is impossible at these
        // dimensions, so report it rather than silently saving an over-target file.
        let minimum = try encode(image, format: .jpeg, quality: 0.0, metadata: metadata)
        guard minimum.count <= targetBytes else { throw ExportError.targetSizeUnreachable }
        return minimum
    }

    /// Encode then decode back — what the quality preview displays. The decoded image carries the
    /// real compression artifacts of the chosen format/quality (or target size), and `byteCount`
    /// is the encoded file size. Uses the same format/target paths as Save/Drag, so the preview
    /// matches what gets written. Throws if encoding fails (incl. an unreachable target size).
    static func encodeAndDecode(
        _ image: CGImage,
        format: ExportFormat,
        quality: Double,
        targetBytes: Int?,
        metadata: [String: Any] = [:]
    ) throws -> (image: CGImage?, byteCount: Int) {
        let data: Data
        if format == .jpeg, let targetBytes {
            data = try encodeJPEGToTargetSize(image, targetBytes: targetBytes, metadata: metadata)
        } else {
            data = try encode(image, format: format, quality: quality, metadata: metadata)
        }
        return (decode(data), data.count)
    }

    /// Decode encoded image data back to a CGImage via ImageIO (handles JPEG/PNG/TIFF/GIF and,
    /// since macOS can decode — though not encode — WebP, that too). nil if the data isn't a
    /// decodable image.
    static func decode(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// Encode a CGImage to lossy WebP via libwebp. macOS's ImageIO can read WebP but has
    /// no WebP encoder, so this is the one format that does not go through CGImageDestination.
    /// When `metadata` carries usable EXIF/TIFF/GPS/IPTC, the bare bitstream is wrapped in a RIFF
    /// container with an "EXIF" chunk via the WebPMux API so the camera/date/GPS data survives;
    /// with empty metadata the output is the bare `WebPEncodeRGBA` bitstream, byte-for-byte as before.
    /// We carry EXIF only — never the source ICC profile — because the pixels are drawn into an
    /// sRGB context below, so an inherited non-sRGB ICC profile would mismatch the encoded pixels.
    private static func encodeWebP(
        _ image: CGImage,
        quality: Double,
        metadata: [String: Any] = [:]
    ) throws -> Data {
        let width  = image.width
        let height = image.height
        let bytesPerRow = width * 4
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw ExportError.pixelBufferCreationFailed }

        // CGContext produces premultiplied alpha; libwebp expects straight (un-premultiplied) RGBA.
        var i = 0
        while i < buffer.count {
            let a = buffer[i + 3]
            if a > 0 && a < 255 {
                let af = Double(a)
                buffer[i]     = UInt8(min(255, Double(buffer[i])     * 255 / af))
                buffer[i + 1] = UInt8(min(255, Double(buffer[i + 1]) * 255 / af))
                buffer[i + 2] = UInt8(min(255, Double(buffer[i + 2]) * 255 / af))
            }
            i += 4
        }

        let qualityFactor = Float(min(max(quality, 0), 1) * 100)
        var output: UnsafeMutablePointer<UInt8>?
        let encodedSize = buffer.withUnsafeBufferPointer { ptr in
            WebPEncodeRGBA(ptr.baseAddress, Int32(width), Int32(height),
                           Int32(bytesPerRow), qualityFactor, &output)
        }
        guard encodedSize > 0, let out = output else {
            throw ExportError.webpEncodingFailed
        }
        defer { WebPFree(out) }
        let bitstream = Data(bytes: out, count: encodedSize)

        // No usable metadata → return the bare bitstream exactly as before (no mux wrapping).
        guard let exif = MetadataCarrier.exifBlob(from: metadata, image: image) else {
            return bitstream
        }
        return muxWebP(bitstream: bitstream, exif: exif) ?? bitstream
    }

    /// Wraps a bare WebP bitstream in a RIFF container carrying an "EXIF" chunk, via WebPMux.
    /// Uses copy_data=1 throughout so libwebp owns its own copies of the bitstream and EXIF bytes
    /// (our Swift `Data` buffers don't have to outlive the call). Returns `nil` on any mux failure
    /// so the caller falls back to the bare bitstream rather than dropping the image.
    private static func muxWebP(bitstream: Data, exif: Data) -> Data? {
        guard let mux = WebPMuxNew() else { return nil }
        defer { WebPMuxDelete(mux) }

        let setOK = bitstream.withUnsafeBytes { rawBitstream -> Bool in
            var image = WebPData(bytes: rawBitstream.bindMemory(to: UInt8.self).baseAddress,
                                 size: bitstream.count)
            guard WebPMuxSetImage(mux, &image, 1) == WEBP_MUX_OK else { return false }

            return exif.withUnsafeBytes { rawExif -> Bool in
                var chunk = WebPData(bytes: rawExif.bindMemory(to: UInt8.self).baseAddress,
                                     size: exif.count)
                // "EXIF" fourcc, passed as the const char[4] the API expects.
                let fourcc: [CChar] = [0x45, 0x58, 0x49, 0x46] // 'E','X','I','F'
                return WebPMuxSetChunk(mux, fourcc, &chunk, 1) == WEBP_MUX_OK
            }
        }
        guard setOK else { return nil }

        var assembled = WebPData()
        WebPDataInit(&assembled)
        guard WebPMuxAssemble(mux, &assembled) == WEBP_MUX_OK, let bytes = assembled.bytes else {
            WebPDataClear(&assembled)
            return nil
        }
        defer { WebPDataClear(&assembled) }
        return Data(bytes: bytes, count: assembled.size)
    }
}
