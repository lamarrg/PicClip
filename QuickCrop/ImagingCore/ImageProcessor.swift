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

    /// Desaturate to greyscale using CIColorControls.
    static func desaturateImage(_ image: CGImage) -> CGImage? {
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIColorControls") else { return nil }
        filter.setValue(ci,  forKey: kCIInputImageKey)
        filter.setValue(0.0, forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }
}
