import XCTest
import ImageIO
@testable import QuickCrop

final class ImagingCoreTests: XCTestCase {

    // MARK: - Helper

    static func makeTestImage(
        width: Int = 100, height: Int = 100,
        r: UInt8 = 200, g: UInt8 = 100, b: UInt8 = 50
    ) -> CGImage {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 255, count: height * bytesPerRow)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = r; pixels[i+1] = g; pixels[i+2] = b; pixels[i+3] = 255
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil, shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    /// A many-colored gradient (tens of thousands of distinct colors), so quantizing to ≤256
    /// colors measurably shrinks the file vs a lossless PNG.
    static func makeGradientImage(width: Int = 256, height: Int = 256) -> CGImage {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 255, count: height * bytesPerRow)
        for y in 0..<height {
            for x in 0..<width {
                let i = y * bytesPerRow + x * 4
                pixels[i]   = UInt8(x & 0xFF)
                pixels[i+1] = UInt8(y & 0xFF)
                pixels[i+2] = UInt8((x &+ y) & 0xFF)
                pixels[i+3] = 255
            }
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil, shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    // MARK: - ViewGeometry

    func testImageRect_landscapeImageInPortraitView() {
        let rect = ViewGeometry.imageRect(
            forImageSize: CGSize(width: 200, height: 100),
            in: CGSize(width: 100, height: 150)
        )
        // scale = 100/200 = 0.5; height = 50; offsetY = (150-50)/2 = 50
        XCTAssertEqual(rect.origin.x, 0,   accuracy: 0.01)
        XCTAssertEqual(rect.origin.y, 50,  accuracy: 0.01)
        XCTAssertEqual(rect.width,  100,   accuracy: 0.01)
        XCTAssertEqual(rect.height,  50,   accuracy: 0.01)
    }

    func testImageRect_portraitImageInLandscapeView() {
        let rect = ViewGeometry.imageRect(
            forImageSize: CGSize(width: 100, height: 200),
            in: CGSize(width: 300, height: 200)
        )
        // imageAspect=0.5 < viewAspect=1.5 → scale = 200/200 = 1.0
        // width = 100, offsetX = (300-100)/2 = 100
        XCTAssertEqual(rect.origin.x, 100, accuracy: 0.01)
        XCTAssertEqual(rect.origin.y, 0,   accuracy: 0.01)
        XCTAssertEqual(rect.width,  100,   accuracy: 0.01)
        XCTAssertEqual(rect.height, 200,   accuracy: 0.01)
    }

    func testViewRectToCrop_roundTrip() {
        let imageRect  = CGRect(x: 50, y: 25, width: 200, height: 100)
        let normalized = CGRect(x: 0.1, y: 0.2, width: 0.6, height: 0.5)
        let viewRect   = ViewGeometry.cropRectToView(normalized, imageRect: imageRect)
        let back       = ViewGeometry.viewRectToCrop(viewRect, imageRect: imageRect)
        XCTAssertEqual(back.minX,   normalized.minX,   accuracy: 0.001)
        XCTAssertEqual(back.minY,   normalized.minY,   accuracy: 0.001)
        XCTAssertEqual(back.width,  normalized.width,  accuracy: 0.001)
        XCTAssertEqual(back.height, normalized.height, accuracy: 0.001)
    }

    // MARK: - ViewGeometry aspect locking

    func testNormalizedWidthPerHeight_squareImage_returnsRatio() {
        // Square image: normalized aspect == pixel aspect, so k == ratio.
        let imageRect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let k = ViewGeometry.normalizedWidthPerHeight(forAspect: 16.0 / 9.0, imageRect: imageRect)
        XCTAssertEqual(k, 16.0 / 9.0, accuracy: 0.0001)
    }

    func testNormalizedWidthPerHeight_landscapeImage_accountsForPixelAspect() {
        // 200x100 image. A 1:1 (square) selection must be twice as tall (normalized) as wide:
        // k = ratio * IH/IW = 1 * 100/200 = 0.5.
        let imageRect = CGRect(x: 0, y: 0, width: 200, height: 100)
        let k = ViewGeometry.normalizedWidthPerHeight(forAspect: 1.0, imageRect: imageRect)
        XCTAssertEqual(k, 0.5, accuracy: 0.0001)
    }

    func testSnap_squareRatioOnLandscapeImage_producesSquarePixels() {
        // 200x100 image, full-frame crop, lock to 1:1. Result must be square in *pixels*.
        let imageRect = CGRect(x: 0, y: 0, width: 200, height: 100)
        let snapped = ViewGeometry.snap(CGRect(x: 0, y: 0, width: 1, height: 1),
                                        toAspect: 1.0, imageRect: imageRect)
        let pxW = snapped.width  * imageRect.width
        let pxH = snapped.height * imageRect.height
        XCTAssertEqual(pxW, pxH, accuracy: 0.01)
        // Stays within the image and centered.
        XCTAssertGreaterThanOrEqual(snapped.minX, -0.0001)
        XCTAssertLessThanOrEqual(snapped.maxX, 1.0001)
        XCTAssertEqual(snapped.midX, 0.5, accuracy: 0.0001)
        XCTAssertEqual(snapped.midY, 0.5, accuracy: 0.0001)
    }

    func testSnap_matchesTargetPixelRatio() {
        // 100x100 image, lock to 3:2 → cropped pixel width/height must equal 1.5.
        let imageRect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let snapped = ViewGeometry.snap(CGRect(x: 0, y: 0, width: 1, height: 1),
                                        toAspect: 3.0 / 2.0, imageRect: imageRect)
        let pxRatio = (snapped.width * imageRect.width) / (snapped.height * imageRect.height)
        XCTAssertEqual(pxRatio, 1.5, accuracy: 0.001)
        XCTAssertLessThanOrEqual(snapped.height, 1.0001)
    }

    func testSnap_outputSizeHonorsRatioExactly_acrossImageSizes() {
        // Regression for the "1000:300 came out 1000x302" report: once the selection is snapped
        // to the lock, the output size readout (snap → base output px → uniform scale to a target
        // width → round) must land on an exact 1000x300, regardless of the source dimensions.
        let ratio = 1000.0 / 300.0
        let sizes: [(Int, Int)] = [(4032, 3024), (3024, 4032), (6000, 4000),
                                   (1920, 1080), (1234, 567), (4096, 2731)]
        for (iw, ih) in sizes {
            let imageRect = CGRect(x: 0, y: 0, width: CGFloat(iw), height: CGFloat(ih))
            let snapped = ViewGeometry.snap(CGRect(x: 0, y: 0, width: 1, height: 1),
                                            toAspect: ratio, imageRect: imageRect)
            let baseW = Double(iw) * Double(snapped.width)
            let scale = min(max(1000.0 / baseW, 0.1), 4.0)   // user types width = 1000
            let out = ViewGeometry.outputPixelSize(sourceWidth: iw, sourceHeight: ih,
                                                   crop: snapped, scale: scale)
            XCTAssertEqual(out.width,  1000, "width for \(iw)x\(ih)")
            XCTAssertEqual(out.height, 300,  "height for \(iw)x\(ih)")
        }
    }

    func testResize_producesExactDimensions() {
        let source  = Self.makeTestImage(width: 4032, height: 1210)
        let resized = ImageProcessor.resize(source, toWidth: 1000, height: 300)
        XCTAssertEqual(resized?.width,  1000)
        XCTAssertEqual(resized?.height, 300)
    }

    func testExportPipeline_outputMatchesReadout_lockedRatio() {
        // End-to-end: crop a real source to a snapped 1000:300 selection, then resize to the
        // shared output size — the file dimensions must equal the readout exactly (regression for
        // "readout 1000×300 but exported file 1004×303"), where integer cropping + a float scale
        // factor used to drift.
        let ratio = 1000.0 / 300.0
        let sizes: [(Int, Int)] = [(4032, 3024), (6000, 4000), (3024, 4032)]
        for (iw, ih) in sizes {
            let source = Self.makeTestImage(width: iw, height: ih)
            let imageRect = CGRect(x: 0, y: 0, width: CGFloat(iw), height: CGFloat(ih))
            let snapped = ViewGeometry.snap(CGRect(x: 0, y: 0, width: 1, height: 1),
                                            toAspect: ratio, imageRect: imageRect)
            let baseW = Double(iw) * Double(snapped.width)
            let scale = min(max(1000.0 / baseW, 0.1), 4.0)
            let target = ViewGeometry.outputPixelSize(sourceWidth: iw, sourceHeight: ih,
                                                      crop: snapped, scale: scale)
            let cropped = ImageProcessor.cropImage(source, to: snapped)!
            let file    = ImageProcessor.resize(cropped, toWidth: target.width, height: target.height)
            XCTAssertEqual(file?.width,  target.width,  "file width for \(iw)x\(ih)")
            XCTAssertEqual(file?.height, target.height, "file height for \(iw)x\(ih)")
            XCTAssertEqual(file?.width,  1000, "exact width for \(iw)x\(ih)")
            XCTAssertEqual(file?.height, 300,  "exact height for \(iw)x\(ih)")
        }
    }

    // MARK: - ViewGeometry zoom & pan

    func testZoomedImageRect_identityAtZoom1() {
        // At zoom 1 with no pan, the displayed rect equals the fit rect (centered, unscaled).
        let fit = CGRect(x: 10, y: 20, width: 80, height: 60)
        let out = ViewGeometry.zoomedImageRect(fit: fit, canvasSize: CGSize(width: 100, height: 100),
                                               zoom: 1, pan: .zero)
        XCTAssertEqual(out.origin.x, fit.origin.x, accuracy: 0.001)
        XCTAssertEqual(out.origin.y, fit.origin.y, accuracy: 0.001)
        XCTAssertEqual(out.width,  fit.width,  accuracy: 0.001)
        XCTAssertEqual(out.height, fit.height, accuracy: 0.001)
    }

    func testZoomedImageRect_scalesAndClampsPan() {
        // 100×100 canvas, square fit filling it, zoom 2 → 200×200. Max pan on each axis is
        // (200-100)/2 = 50, so an over-large pan clamps and the image edge meets the canvas edge.
        let fit = CGRect(x: 0, y: 0, width: 100, height: 100)
        let canvas = CGSize(width: 100, height: 100)
        let out = ViewGeometry.zoomedImageRect(fit: fit, canvasSize: canvas, zoom: 2,
                                               pan: CGSize(width: 999, height: -999))
        XCTAssertEqual(out.width,  200, accuracy: 0.001)
        XCTAssertEqual(out.height, 200, accuracy: 0.001)
        // origin = (100-200)/2 + clampedPan(±50) → x = -50 + 50 = 0; y = -50 - 50 = -100
        XCTAssertEqual(out.minX,  0,    accuracy: 0.001)   // right-clamped: left edge at canvas left
        XCTAssertEqual(out.minY, -100,  accuracy: 0.001)   // up-clamped: bottom edge at canvas bottom
    }

    func testClampPan_lockedToZeroWhenImageFitsCanvas() {
        // Zoom 1: the scaled image isn't larger than the canvas, so pan is forced to centered (0).
        let fit = CGRect(x: 0, y: 0, width: 80, height: 60)
        let p = ViewGeometry.clampPan(CGSize(width: 30, height: 30),
                                      fit: fit, canvasSize: CGSize(width: 100, height: 100), zoom: 1)
        XCTAssertEqual(p.width,  0, accuracy: 0.001)
        XCTAssertEqual(p.height, 0, accuracy: 0.001)
    }

    func testPanForAnchoredZoom_keepsCursorPointFixed() {
        // Zooming 1→2 anchored at (75,75): that canvas point must still map to the same image
        // location afterward (cursor-anchored zoom), i.e. land back at x=75 in the new rect.
        let fit = CGRect(x: 0, y: 0, width: 100, height: 100)
        let canvas = CGSize(width: 100, height: 100)
        let anchor = CGPoint(x: 75, y: 75)
        let newPan = ViewGeometry.panForAnchoredZoom(anchor: anchor, canvasSize: canvas, fit: fit,
                                                     oldZoom: 1, newZoom: 2, oldPan: .zero)
        let after = ViewGeometry.zoomedImageRect(fit: fit, canvasSize: canvas, zoom: 2, pan: newPan)
        // The fraction of the anchor within the old image (0.75) must sit under the anchor again.
        XCTAssertEqual(after.minX + 0.75 * after.width,  75, accuracy: 0.001)
        XCTAssertEqual(after.minY + 0.75 * after.height, 75, accuracy: 0.001)
    }

    // MARK: - ImageProcessor.cropImage

    func testCropImage_centerQuarter() {
        let source  = Self.makeTestImage(width: 100, height: 100)
        let cropped = ImageProcessor.cropImage(source, to: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertNotNil(cropped)
        XCTAssertEqual(cropped?.width,  50)
        XCTAssertEqual(cropped?.height, 50)
    }

    func testCropImage_fullRect_returnsSameSize() {
        let source  = Self.makeTestImage(width: 200, height: 150)
        let cropped = ImageProcessor.cropImage(source, to: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertNotNil(cropped)
        XCTAssertEqual(cropped?.width,  200)
        XCTAssertEqual(cropped?.height, 150)
    }

    func testCropImage_topLeftQuarter() {
        let source  = Self.makeTestImage(width: 80, height: 60)
        let cropped = ImageProcessor.cropImage(source, to: CGRect(x: 0, y: 0, width: 0.5, height: 0.5))
        XCTAssertEqual(cropped?.width,  40)
        XCTAssertEqual(cropped?.height, 30)
    }

    // MARK: - ImageProcessor.rotateImage (added M5 — fails until then)

    func testRotateImage_90degrees_swapsDimensions() {
        let source  = Self.makeTestImage(width: 100, height: 60)
        let rotated = ImageProcessor.rotateImage(source, degrees: 90)
        XCTAssertNotNil(rotated)
        XCTAssertEqual(rotated?.width,  60)
        XCTAssertEqual(rotated?.height, 100)
    }

    func testRotateImage_0degrees_returnsSameSize() {
        let source  = Self.makeTestImage(width: 100, height: 60)
        let rotated = ImageProcessor.rotateImage(source, degrees: 0)
        XCTAssertNotNil(rotated)
        XCTAssertEqual(rotated?.width,  100)
        XCTAssertEqual(rotated?.height, 60)
    }

    // MARK: - ImageProcessor.applyOrientation (EXIF orientation baked into pixels on load)

    func testApplyOrientation_default_returnsSameInstance() {
        let source = Self.makeTestImage(width: 80, height: 60)
        // Orientation 1 is already upright — no render, same pixels returned.
        XCTAssertTrue(ImageProcessor.applyOrientation(source, exifOrientation: 1) === source)
    }

    func testApplyOrientation_rotated90_swapsDimensions() {
        // Orientations 5–8 imply a 90° turn, so an 80×60 image becomes 60×80 once baked in.
        let source = Self.makeTestImage(width: 80, height: 60)
        let result = ImageProcessor.applyOrientation(source, exifOrientation: 6)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  60)
        XCTAssertEqual(result?.height, 80)
    }

    // MARK: - ImageProcessor.flipImage (added M5)

    func testFlipImage_horizontal_sameSize() {
        let source  = Self.makeTestImage(width: 100, height: 60)
        let flipped = ImageProcessor.flipImage(source, horizontal: true, vertical: false)
        XCTAssertNotNil(flipped)
        XCTAssertEqual(flipped?.width,  100)
        XCTAssertEqual(flipped?.height, 60)
    }

    func testFlipImage_noFlip_returnsOriginal() {
        let source = Self.makeTestImage(width: 100, height: 60)
        let result = ImageProcessor.flipImage(source, horizontal: false, vertical: false)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  100)
        XCTAssertEqual(result?.height, 60)
    }

    // MARK: - ImageProcessor.scaleImage (added M6)

    func testScaleImage_half() {
        let source = Self.makeTestImage(width: 100, height: 60)
        let scaled = ImageProcessor.scaleImage(source, factor: 0.5)
        XCTAssertNotNil(scaled)
        XCTAssertEqual(scaled?.width,  50)
        XCTAssertEqual(scaled?.height, 30)
    }

    func testScaleImage_double() {
        let source = Self.makeTestImage(width: 50, height: 40)
        let scaled = ImageProcessor.scaleImage(source, factor: 2.0)
        XCTAssertNotNil(scaled)
        XCTAssertEqual(scaled?.width,  100)
        XCTAssertEqual(scaled?.height, 80)
    }

    func testScaleImage_identity() {
        let source = Self.makeTestImage(width: 80, height: 60)
        let scaled = ImageProcessor.scaleImage(source, factor: 1.0)
        XCTAssertNotNil(scaled)
        XCTAssertEqual(scaled?.width,  80)
        XCTAssertEqual(scaled?.height, 60)
    }

    // MARK: - Effects (added M7)

    func testSharpenImage_returnsImage() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.sharpenImage(source, amount: 0.5)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  source.width)
        XCTAssertEqual(result?.height, source.height)
    }

    func testSharpenImage_zeroAmount_returnsOriginal() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.sharpenImage(source, amount: 0)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  source.width)
        XCTAssertEqual(result?.height, source.height)
    }

    func testGrayscaleImage_fullAmount_returnsImage() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.applyGrayscale(source, amount: 1.0)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  source.width)
        XCTAssertEqual(result?.height, source.height)
    }

    func testGrayscaleImage_zeroAmount_returnsOriginal() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.applyGrayscale(source, amount: 0)
        XCTAssertNotNil(result)
    }

    func testSepiaImage_returnsImage() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.applySepia(source, amount: 0.8)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  source.width)
        XCTAssertEqual(result?.height, source.height)
    }

    func testRGBImage_identity_returnsOriginal() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.applyRGB(source, red: 1.0, green: 1.0, blue: 1.0)
        XCTAssertNotNil(result)
    }

    func testRGBImage_channelScale_returnsImage() {
        let source = Self.makeTestImage()
        let result = ImageProcessor.applyRGB(source, red: 1.5, green: 0.5, blue: 0.8)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.width,  source.width)
        XCTAssertEqual(result?.height, source.height)
    }

    // MARK: - Exporter (added M8)

    func testEncode_jpeg_producesData() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .jpeg, quality: 0.8)
        XCTAssertGreaterThan(data.count, 100)
        XCTAssertEqual(data[0], 0xFF)
        XCTAssertEqual(data[1], 0xD8)
        XCTAssertEqual(data[2], 0xFF)
    }

    func testEncode_png_producesData() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .png)
        XCTAssertGreaterThan(data.count, 100)
        XCTAssertEqual(data[0], 0x89)
        XCTAssertEqual(data[1], 0x50)
    }

    func testEncode_tiff_producesData() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .tiff)
        XCTAssertGreaterThan(data.count, 100)
    }

    func testEncode_gif_producesData() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .gif)
        XCTAssertGreaterThan(data.count, 10)
        XCTAssertEqual(data[0], UInt8(ascii: "G"))
        XCTAssertEqual(data[1], UInt8(ascii: "I"))
        XCTAssertEqual(data[2], UInt8(ascii: "F"))
    }

    func testEncode_webp_producesData() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .webp, quality: 0.8)
        XCTAssertGreaterThan(data.count, 20)
        // RIFF container: bytes 0–3 "RIFF", bytes 8–11 "WEBP"
        XCTAssertEqual(data[0], UInt8(ascii: "R"))
        XCTAssertEqual(data[1], UInt8(ascii: "I"))
        XCTAssertEqual(data[2], UInt8(ascii: "F"))
        XCTAssertEqual(data[3], UInt8(ascii: "F"))
        XCTAssertEqual(data[8],  UInt8(ascii: "W"))
        XCTAssertEqual(data[9],  UInt8(ascii: "E"))
        XCTAssertEqual(data[10], UInt8(ascii: "B"))
        XCTAssertEqual(data[11], UInt8(ascii: "P"))
    }

    func testEncode_webp_carriesExifMetadata() throws {
        let img = Self.makeTestImage()
        let metadata: [String: Any] = [
            kCGImagePropertyExifDictionary as String: [
                kCGImagePropertyExifUserComment as String: "QuickCropTest",
            ],
            kCGImagePropertyTIFFDictionary as String: [
                kCGImagePropertyTIFFMake as String: "QuickCrop",
            ],
        ]
        let data = try ImageExporter.encode(img, format: .webp, quality: 0.8, metadata: metadata)

        // Still a valid RIFF/WEBP container after mux wrapping.
        XCTAssertEqual(data[0], UInt8(ascii: "R"))
        XCTAssertEqual(data[8], UInt8(ascii: "W"))

        // The "EXIF" fourcc is present in the assembled RIFF container.
        let exifFourcc = Data("EXIF".utf8)
        XCTAssertNotNil(data.range(of: exifFourcc), "WebP should contain an EXIF chunk")

        // Round-trip through Apple's own ImageIO WebP reader: the EXIF/TIFF tags must survive.
        // Note: the WebP "EXIF" chunk carries the bare TIFF block (no "Exif\0\0" prefix) — that is
        // the form ImageIO reads back here.
        let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let props = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]
        )
        let tiff = try XCTUnwrap(props[kCGImagePropertyTIFFDictionary as String] as? [String: Any])
        XCTAssertEqual(tiff[kCGImagePropertyTIFFMake as String] as? String, "QuickCrop")
        let exif = try XCTUnwrap(props[kCGImagePropertyExifDictionary as String] as? [String: Any])
        XCTAssertEqual(exif[kCGImagePropertyExifUserComment as String] as? String, "QuickCropTest")
    }

    func testEncode_webp_noMetadata_hasNoExifChunk() throws {
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .webp, quality: 0.8, metadata: [:])
        // Valid RIFF/WEBP container.
        XCTAssertEqual(data[0],  UInt8(ascii: "R"))
        XCTAssertEqual(data[1],  UInt8(ascii: "I"))
        XCTAssertEqual(data[2],  UInt8(ascii: "F"))
        XCTAssertEqual(data[3],  UInt8(ascii: "F"))
        XCTAssertEqual(data[8],  UInt8(ascii: "W"))
        XCTAssertEqual(data[9],  UInt8(ascii: "E"))
        XCTAssertEqual(data[10], UInt8(ascii: "B"))
        XCTAssertEqual(data[11], UInt8(ascii: "P"))
        // No "EXIF" chunk fourcc when metadata is empty.
        XCTAssertNil(data.range(of: Data("EXIF".utf8)),
                     "WebP with empty metadata must contain no EXIF chunk")
    }

    func testEncode_avif_producesData() throws {
        // AVIF encoding is only available on newer macOS; skip where the host can't encode it
        // (the format is runtime-gated out of the picker there too).
        try XCTSkipUnless(ExportFormat.available.contains(.avif),
                          "AVIF encoder unavailable on this macOS")
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .avif, quality: 0.8)
        XCTAssertGreaterThan(data.count, 100)
        // AVIF is an ISOBMFF/HEIF container: bytes 4–7 are the "ftyp" box type.
        XCTAssertEqual(data[4], UInt8(ascii: "f"))
        XCTAssertEqual(data[5], UInt8(ascii: "t"))
        XCTAssertEqual(data[6], UInt8(ascii: "y"))
        XCTAssertEqual(data[7], UInt8(ascii: "p"))
    }

    func testEncode_avif_quality100_finalizes() throws {
        // Regression: ImageIO's AVIF encoder fails to finalize at exactly quality 1.0, so the
        // encoder caps AVIF just below — a 100% request must still produce a valid AVIF file.
        try XCTSkipUnless(ExportFormat.available.contains(.avif),
                          "AVIF encoder unavailable on this macOS")
        let img  = Self.makeTestImage()
        let data = try ImageExporter.encode(img, format: .avif, quality: 1.0)
        XCTAssertGreaterThan(data.count, 100)
        XCTAssertEqual(data[4], UInt8(ascii: "f"))  // "ftyp" box → valid AVIF/ISOBMFF
    }

    func testEncodeAndDecode_avif_roundTrips() throws {
        try XCTSkipUnless(ExportFormat.available.contains(.avif),
                          "AVIF encoder unavailable on this macOS")
        let img = Self.makeTestImage(width: 80, height: 60)
        let result = try ImageExporter.encodeAndDecode(img, format: .avif, quality: 0.7, targetBytes: nil)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.image?.width,  80)
        XCTAssertEqual(result.image?.height, 60)
        XCTAssertGreaterThan(result.byteCount, 100)
    }

    func testLossyPNG_producesIndexedPNG_andDecodes() throws {
        // PNG-8 goes through the CQuantPNG (libimagequant + libspng) seam, not ImageExporter.
        let img   = Self.makeGradientImage(width: 256, height: 256)
        let lossy = try LossyPNGEncoder.encode(img, quality: 0.8)

        // Valid PNG signature (0x89 'P' 'N' 'G').
        XCTAssertGreaterThan(lossy.count, 100)
        XCTAssertEqual(lossy[0], 0x89)
        XCTAssertEqual(lossy[1], UInt8(ascii: "P"))
        XCTAssertEqual(lossy[2], UInt8(ascii: "N"))
        XCTAssertEqual(lossy[3], UInt8(ascii: "G"))

        // The IHDR color-type byte (offset 25) must be 3 = indexed/palette — the deterministic proof
        // that quantization happened. A lossless CGImageDestination PNG is truecolor (type 2/6), so
        // this is what distinguishes PNG-8 from plain PNG. (Comparing byte sizes is image-dependent:
        // a smooth gradient compresses *better* losslessly than as a dithered palette, so size is
        // not a reliable invariant.)
        XCTAssertEqual(lossy[25], 3, "PNG-8 output should be an indexed/palette PNG (IHDR color type 3)")

        // Decodes via ImageIO at the original dimensions.
        let decoded = ImageExporter.decode(lossy)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.width,  256)
        XCTAssertEqual(decoded?.height, 256)
    }

    func testLossyPNG_qualityDialChangesPalette() throws {
        // The real dial: a lower quality must produce a smaller palette than a higher one. Proven by
        // counting distinct colors in the decoded result (dithering only reuses palette colors, so
        // distinct colors ≤ palette size).
        let img  = Self.makeGradientImage(width: 128, height: 128)
        let low  = try LossyPNGEncoder.encode(img, quality: 0.12)
        let high = try LossyPNGEncoder.encode(img, quality: 1.0)
        XCTAssertEqual(low[25],  3)   // both indexed PNGs
        XCTAssertEqual(high[25], 3)

        let lowColors  = Self.distinctColors(in: ImageExporter.decode(low))
        let highColors = Self.distinctColors(in: ImageExporter.decode(high))
        XCTAssertLessThan(lowColors, highColors,
            "low-quality PNG-8 should use fewer palette colors (\(lowColors)) than high (\(highColors))")
        XCTAssertLessThanOrEqual(lowColors, 64, "low quality should yield a small palette, got \(lowColors)")
    }

    /// Count the distinct RGBA colors in a decoded image (used to prove the PNG-8 palette shrank).
    static func distinctColors(in image: CGImage?) -> Int {
        guard let image else { return -1 }
        let w = image.width, h = image.height
        let bpr = w * 4
        var px = [UInt8](repeating: 0, count: h * bpr)
        px.withUnsafeMutableBytes { raw in
            if let ctx = CGContext(data: raw.baseAddress, width: w, height: h,
                                   bitsPerComponent: 8, bytesPerRow: bpr,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        var set = Set<UInt32>()
        var i = 0
        while i < px.count {
            set.insert((UInt32(px[i]) << 24) | (UInt32(px[i+1]) << 16)
                       | (UInt32(px[i+2]) << 8) | UInt32(px[i+3]))
            i += 4
        }
        return set.count
    }

    func testTargetSizeJPEG_resultBelowTarget() throws {
        let img  = Self.makeTestImage(width: 300, height: 300)
        let data = try ImageExporter.encodeJPEGToTargetSize(img, targetBytes: 5_000)
        XCTAssertLessThanOrEqual(data.count, 5_000,
            "Result \(data.count) bytes exceeds 5000 byte target")
    }

    func testTargetSizeJPEG_impossibleTarget_throws() {
        // A 10-byte target is below even an empty JPEG's headers, so the request is impossible —
        // it must throw rather than silently return an over-target file.
        let img = Self.makeTestImage(width: 600, height: 600)
        XCTAssertThrowsError(try ImageExporter.encodeJPEGToTargetSize(img, targetBytes: 10)) { error in
            guard case ExportError.targetSizeUnreachable = error else {
                return XCTFail("expected .targetSizeUnreachable, got \(error)")
            }
        }
    }

    // MARK: - Exporter.encodeAndDecode (quality preview: encode then decode back)
    //
    // The quality preview encodes the edit to the chosen format/quality (or target size) and
    // decodes it back, so the canvas shows the real compression result + its file size. These pin
    // that round-trip: the decoded image has the input's dimensions and the byte count is real.

    func testEncodeAndDecode_jpeg_roundTripsToInputDimensions() throws {
        let img = Self.makeTestImage(width: 120, height: 90)
        let result = try ImageExporter.encodeAndDecode(img, format: .jpeg, quality: 0.6, targetBytes: nil)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.image?.width,  120)
        XCTAssertEqual(result.image?.height, 90)
        XCTAssertGreaterThan(result.byteCount, 100)
    }

    func testEncodeAndDecode_png_roundTrips() throws {
        let img = Self.makeTestImage(width: 64, height: 48)
        let result = try ImageExporter.encodeAndDecode(img, format: .png, quality: 1.0, targetBytes: nil)
        XCTAssertNotNil(result.image)
        XCTAssertEqual(result.image?.width,  64)
        XCTAssertEqual(result.image?.height, 48)
        XCTAssertGreaterThan(result.byteCount, 100)
    }

    func testEncodeAndDecode_webp_roundTrips() throws {
        // libwebp encodes; ImageIO decodes (macOS can decode WebP though it can't encode it).
        let img = Self.makeTestImage(width: 64, height: 64)
        let result = try ImageExporter.encodeAndDecode(img, format: .webp, quality: 0.7, targetBytes: nil)
        XCTAssertNotNil(result.image, "ImageIO should decode the WebP libwebp produced")
        XCTAssertGreaterThan(result.byteCount, 20)
    }

    func testEncodeAndDecode_jpegTargetSize_honorsBudgetAndDecodes() throws {
        let img = Self.makeTestImage(width: 300, height: 300)
        let result = try ImageExporter.encodeAndDecode(img, format: .jpeg, quality: 1.0, targetBytes: 5_000)
        XCTAssertLessThanOrEqual(result.byteCount, 5_000,
            "Preview byte count \(result.byteCount) exceeds the 5000-byte target")
        XCTAssertNotNil(result.image)
    }

    // MARK: - AppModel processed-display cache
    //
    // The canvas render is memoized so a crop drag (dozens of updates/sec) reuses the last
    // render instead of re-running Core Image every move. The crop lives in CropState,
    // separate from this cache, so it isn't even an input. These pin the cache: a repeated
    // call with no change hits it; a real input change misses it.

    @MainActor
    func testProcessedDisplay_cachesAcrossRepeatedCalls() {
        let model = AppModel()
        model.loadImage(Self.makeTestImage(width: 64, height: 64))
        // Force a non-identity render so the cache holds a processed copy, not the source.
        model.grayscaleAmount = 1.0

        let first = model.processedDisplayImage()
        XCTAssertNotNil(first)

        // A repeated call with no input change must reuse the cached instance.
        let again = model.processedDisplayImage()
        XCTAssertTrue(first === again,
            "Repeated call with no input change should reuse the cached display render")
    }

    @MainActor
    func testProcessedDisplay_recomputesWhenAnInputChanges() {
        let model = AppModel()
        model.loadImage(Self.makeTestImage(width: 64, height: 64))
        model.grayscaleAmount = 1.0

        let first = model.processedDisplayImage()
        // A real input change (sepia) must produce a fresh render.
        model.sepiaAmount = 0.8
        let afterEffect = model.processedDisplayImage()
        XCTAssertFalse(first === afterEffect,
            "An effect change should recompute the display render")
    }

    @MainActor
    func testLoadImage_bakesOrientationAndStripsTag() {
        // Regression for the EXIF-orientation bug: a photo with an orientation flag must be baked
        // upright on load AND have its orientation tag dropped, so it neither displays sideways
        // nor gets re-rotated by an EXIF-aware viewer on export.
        let model  = AppModel()
        let source = Self.makeTestImage(width: 80, height: 60)
        let meta: [String: Any] = [
            kCGImagePropertyOrientation as String: 6,
            kCGImagePropertyTIFFDictionary as String: [
                kCGImagePropertyTIFFOrientation as String: 6
            ]
        ]
        model.loadImage(source, metadata: meta)
        // Pixels baked upright — the 90° orientation swaps the stored dimensions.
        XCTAssertEqual(model.sourceImage?.width,  60)
        XCTAssertEqual(model.sourceImage?.height, 80)
        // Orientation tag dropped at both the top level and inside the TIFF dict.
        XCTAssertNil(model.sourceMetadata[kCGImagePropertyOrientation as String])
        let tiff = model.sourceMetadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFOrientation as String])
    }

    @MainActor
    func testProcessedDisplay_noOpEffectsReturnSourceUnprocessed() {
        let model = AppModel()
        let source = Self.makeTestImage(width: 64, height: 64)
        model.loadImage(source)
        // No rotation, no flip, all effects at defaults → no Core Image render at all.
        XCTAssertTrue(model.processedDisplayImage() === source,
            "With no edits the display image should be the source itself")
    }
}
