import CoreGraphics
import CoreImage
import Foundation

// All functions: CGImage in → CGImage out. No UI imports.
enum ImageProcessor {

    private static let ciContext = CIContext()

    // MARK: - Crop

    /// Crop to a normalized rect (0...1, top-left origin).
    static func cropImage(_ image: CGImage, to normalizedRect: CGRect) -> CGImage? {
        let pixelRect = CGRect(
            x:      normalizedRect.minX   * CGFloat(image.width),
            y:      normalizedRect.minY   * CGFloat(image.height),
            width:  normalizedRect.width  * CGFloat(image.width),
            height: normalizedRect.height * CGFloat(image.height)
        )
        return image.cropping(to: pixelRect)
    }

    // MARK: - Rotate

    /// Rotate image by `degrees` counterclockwise.
    static func rotateImage(_ image: CGImage, degrees: Double) -> CGImage? {
        let radians = CGFloat(degrees * .pi / 180)
        let ci      = CIImage(cgImage: image)
        let rotated = ci.transformed(by: CGAffineTransform(rotationAngle: radians))
        let shift   = CGAffineTransform(translationX: -rotated.extent.minX,
                                        y: -rotated.extent.minY)
        let norm    = rotated.transformed(by: shift)
        return ciContext.createCGImage(norm, from: norm.extent)
    }

    // MARK: - Flip

    /// Flip image horizontally and/or vertically.
    static func flipImage(_ image: CGImage, horizontal: Bool, vertical: Bool) -> CGImage? {
        guard horizontal || vertical else { return image }
        let ci = CIImage(cgImage: image)
        var t  = CGAffineTransform.identity
        if horizontal {
            t = t.scaledBy(x: -1, y: 1)
                 .translatedBy(x: -CGFloat(image.width), y: 0)
        }
        if vertical {
            t = t.scaledBy(x: 1, y: -1)
                 .translatedBy(x: 0, y: -CGFloat(image.height))
        }
        let result = ci.transformed(by: t)
        let shift  = CGAffineTransform(translationX: -result.extent.minX,
                                       y: -result.extent.minY)
        let norm   = result.transformed(by: shift)
        return ciContext.createCGImage(norm, from: norm.extent)
    }

    // MARK: - Orientation

    /// Bake an EXIF orientation (1...8) into the pixels so the result is upright (orientation 1).
    /// `CGImageSourceCreateImageAtIndex` returns the stored pixels *without* applying the
    /// orientation tag, so a photo shot in portrait would otherwise display and export sideways.
    /// Call this on load; the orientation tag is then dropped from the metadata we carry into
    /// exports (see `MetadataCarrier.sanitizedForExport`) so a viewer doesn't re-rotate the file.
    /// Returns the input unchanged for orientation 1 (or any out-of-range value).
    static func applyOrientation(_ image: CGImage, exifOrientation: Int) -> CGImage? {
        guard exifOrientation > 1, exifOrientation <= 8 else { return image }
        let oriented = CIImage(cgImage: image).oriented(forExifOrientation: Int32(exifOrientation))
        return ciContext.createCGImage(oriented, from: oriented.extent)
    }

    // MARK: - Scale

    /// Scale image by factor using Lanczos resampling. Factor 1.0 = original size.
    static func scaleImage(_ image: CGImage, factor: Double) -> CGImage? {
        guard factor > 0 else { return nil }
        guard let filter = CIFilter(name: "CILanczosScaleTransform") else { return nil }
        filter.setValue(CIImage(cgImage: image), forKey: kCIInputImageKey)
        filter.setValue(factor,                  forKey: kCIInputScaleKey)
        filter.setValue(1.0,                     forKey: kCIInputAspectRatioKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: output.extent)
    }

    /// Resize to exact integer pixel dimensions using Lanczos. Unlike `scaleImage(factor:)`,
    /// which inherits Core Image's rounded output extent, this renders into an explicit
    /// `width × height` rect so the result is precisely those dimensions — used by export so the
    /// saved file matches the size readout exactly. Non-uniform scale is allowed (it absorbs the
    /// sub-pixel difference left by integer cropping), but stays sub-pixel in practice.
    static func resize(_ image: CGImage, toWidth width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, image.height > 0, image.width > 0 else { return nil }
        let scaleY = Double(height) / Double(image.height)
        let aspect = (Double(width) / Double(image.width)) / scaleY
        guard let filter = CIFilter(name: "CILanczosScaleTransform") else { return nil }
        filter.setValue(CIImage(cgImage: image), forKey: kCIInputImageKey)
        filter.setValue(scaleY, forKey: kCIInputScaleKey)
        filter.setValue(aspect, forKey: kCIInputAspectRatioKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: CGRect(x: 0, y: 0, width: width, height: height))
    }

    // MARK: - Effects

    /// Sharpen using CISharpenLuminance. amount=0 returns the original unchanged.
    static func sharpenImage(_ image: CGImage, amount: Double) -> CGImage? {
        guard amount > 0 else { return image }
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CISharpenLuminance") else { return nil }
        filter.setValue(ci,     forKey: kCIInputImageKey)
        filter.setValue(amount, forKey: kCIInputSharpnessKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }

    /// Blend toward greyscale. amount=0 = no change, amount=1 = full grey.
    static func applyGrayscale(_ image: CGImage, amount: Double) -> CGImage? {
        guard amount > 0 else { return image }
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIColorControls") else { return nil }
        filter.setValue(ci,                        forKey: kCIInputImageKey)
        filter.setValue(1.0 - Float(amount),       forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }

    /// Apply sepia tone. amount=0 = no change, amount=1 = full sepia.
    static func applySepia(_ image: CGImage, amount: Double) -> CGImage? {
        guard amount > 0 else { return image }
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CISepiaTone") else { return nil }
        filter.setValue(ci,            forKey: kCIInputImageKey)
        filter.setValue(Float(amount), forKey: kCIInputIntensityKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }

    /// Scale individual RGB channels. 1.0 = unchanged, 0 = none of that channel, 2.0 = double.
    static func applyRGB(_ image: CGImage, red: Double, green: Double, blue: Double) -> CGImage? {
        guard red != 1.0 || green != 1.0 || blue != 1.0 else { return image }
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIColorMatrix") else { return nil }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: CGFloat(red),   y: 0, z: 0, w: 0), forKey: "inputRVector")
        filter.setValue(CIVector(x: 0, y: CGFloat(green), z: 0, w: 0), forKey: "inputGVector")
        filter.setValue(CIVector(x: 0, y: 0, z: CGFloat(blue),  w: 0), forKey: "inputBVector")
        filter.setValue(CIVector(x: 0, y: 0, z: 0,              w: 1), forKey: "inputAVector")
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }
}
