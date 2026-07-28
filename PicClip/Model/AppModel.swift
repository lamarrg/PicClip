import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    // Source
    @Published var sourceImage: CGImage?
    @Published var sourceMetadata: [String: Any] = [:]

    // The crop selection lives in a separate `CropState` (bottom of this file), not here, so
    // its high-frequency drag updates don't republish AppModel and re-render the whole
    // toolbar/export/effects bar. This counter bumps on each image load so the view can reset
    // the crop back to the full frame for a new image.
    @Published private(set) var imageGeneration = 0

    // Transform
    @Published var rotationAngle: Double = 0      // degrees
    @Published var flipHorizontal: Bool = false
    @Published var flipVertical: Bool = false
    @Published var scaleFactor: Double = 1.0       // 0.1...4.0

    // Effects
    @Published var sharpenAmount: Double = 0       // 0 = off, 0...1
    @Published var grayscaleAmount: Double = 0     // 0 = full color, 1 = full gray
    @Published var sepiaAmount: Double = 0         // 0 = off, 1 = full sepia
    @Published var redMultiplier: Double = 1.0     // 0...2, 1 = unchanged
    @Published var greenMultiplier: Double = 1.0
    @Published var blueMultiplier: Double = 1.0

    // Export
    @Published var exportFormat: ExportFormat = .jpeg
    @Published var jpegQuality: Double = 0.85
    @Published var targetFileSizeKB: String = ""   // empty = no limit
    // When on, carry the source's EXIF/TIFF/GPS/IPTC into the export; when off, strip it (drops
    // location and camera info). No effect on WebP, which never carries metadata. Default on to
    // preserve the prior behavior; it's an export preference, so not reset on image load.
    @Published var includeMetadata: Bool = true

    // UI state — when true the canvas shows the clean cropped result (crop overlay hidden)
    @Published var cleanPreview: Bool = false

    // Export-in-flight state, shared by the export bar's Save… button and the File ▸ Save… (⌘S)
    // menu command — both call `performSave`, so the spinner and disabled states stay consistent
    // regardless of which one triggered the export.
    @Published var isExporting = false
    @Published var exportError: String?

    // Aspect-ratio lock for the crop selection. Free when `aspectLocked` is false; otherwise
    // the selection holds the `aspectW : aspectH` proportion. `savedRatios` persists across
    // launches so the user can recall ratios they use often.
    @Published var aspectLocked: Bool = false
    @Published var aspectW: Double = 4
    @Published var aspectH: Double = 3
    @Published var savedRatios: [Ratio] = [] { didSet { persistSavedRatios() } }

    private let savedRatiosKey = "savedAspectRatios"

    init() {
        loadSavedRatios()
    }

    /// The locked pixel aspect ratio (W:H) the crop must hold, or nil when Free.
    var aspectRatioValue: Double? {
        guard aspectLocked, aspectW > 0, aspectH > 0 else { return nil }
        return aspectW / aspectH
    }

    func loadImage(_ cgImage: CGImage, metadata: [String: Any] = [:]) {
        // Replacing an already-open image silently destroys the whole editing session (crop,
        // transform, effects) — the app's one unrecoverable action, so make it undoable.
        if sourceImage != nil { registerReplaceImageUndo() }
        // Bake the EXIF orientation into the pixels so the image is upright on screen, then drop
        // the orientation/pixel-dimension tags from the metadata we carry into exports — otherwise
        // an EXIF-aware viewer would re-rotate the already-upright file. See applyOrientation /
        // MetadataCarrier.sanitizedForExport.
        let orientation = (metadata[kCGImagePropertyOrientation as String] as? Int) ?? 1
        sourceImage = ImageProcessor.applyOrientation(cgImage, exifOrientation: orientation) ?? cgImage
        sourceMetadata = MetadataCarrier.sanitizedForExport(metadata)
        rotationAngle = 0
        flipHorizontal = false
        flipVertical = false
        scaleFactor = 1.0
        cleanPreview = false
        resetEffects()
        imageGeneration += 1   // signals views to reset the crop to the full frame
    }

    /// Restores every effect control to its initial, no-op value.
    func resetEffects() {
        sharpenAmount = 0
        grayscaleAmount = 0
        sepiaAmount = 0
        redMultiplier = 1.0
        greenMultiplier = 1.0
        blueMultiplier = 1.0
    }

    /// True when all effects are already at their defaults (nothing to reset).
    var effectsAreDefault: Bool {
        sharpenAmount == 0 && grayscaleAmount == 0 && sepiaAmount == 0 &&
        redMultiplier == 1.0 && greenMultiplier == 1.0 && blueMultiplier == 1.0
    }

    // MARK: - Processed display image (memoized)

    // The source with rotation, flip, and effects applied — what the canvas shows. Crop is
    // drawn by the overlay and scale isn't applied to the display copy, so neither affects
    // this result. The render is cached and only recomputed when an input below changes, so
    // dragging the crop selection (which changes the crop rect dozens of times/sec) reuses
    // the last render instead of pushing the full-resolution image through Core Image each move.
    private var cachedDisplayImage: CGImage?
    private var cachedDisplaySource: CGImage?
    private var cachedDisplayKey: DisplayKey?

    /// The inputs that actually change the processed display image. Excludes the crop rect and
    /// scaleFactor by design — see above.
    private struct DisplayKey: Equatable {
        var rotation: Double
        var flipH: Bool
        var flipV: Bool
        var sharpen: Double
        var red: Double
        var green: Double
        var blue: Double
        var grayscale: Double
        var sepia: Double
    }

    private var currentDisplayKey: DisplayKey {
        DisplayKey(rotation: rotationAngle, flipH: flipHorizontal, flipV: flipVertical,
                   sharpen: sharpenAmount, red: redMultiplier, green: greenMultiplier,
                   blue: blueMultiplier, grayscale: grayscaleAmount, sepia: sepiaAmount)
    }

    /// The source with rotation, flip, and effects applied, for on-screen preview. Memoized:
    /// returns the cached render when the source and every transform/effect input are
    /// unchanged, so crop drags don't re-run the pipeline.
    func processedDisplayImage() -> CGImage? {
        guard let source = sourceImage else {
            cachedDisplayImage = nil
            cachedDisplaySource = nil
            cachedDisplayKey = nil
            return nil
        }

        let key = currentDisplayKey
        if let cached = cachedDisplayImage, cachedDisplaySource === source, cachedDisplayKey == key {
            return cached
        }

        var img = source
        if rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: rotationAngle) ?? img
        }
        if flipHorizontal || flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: flipHorizontal,
                                           vertical: flipVertical) ?? img
        }
        if sharpenAmount > 0 {
            img = ImageProcessor.sharpenImage(img, amount: sharpenAmount) ?? img
        }
        if redMultiplier != 1.0 || greenMultiplier != 1.0 || blueMultiplier != 1.0 {
            img = ImageProcessor.applyRGB(img, red: redMultiplier,
                                          green: greenMultiplier,
                                          blue: blueMultiplier) ?? img
        }
        if grayscaleAmount > 0 {
            img = ImageProcessor.applyGrayscale(img, amount: grayscaleAmount) ?? img
        }
        if sepiaAmount > 0 {
            img = ImageProcessor.applySepia(img, amount: sepiaAmount) ?? img
        }

        cachedDisplayImage = img
        cachedDisplaySource = source
        cachedDisplayKey = key
        return img
    }

    // MARK: - Export pipeline (shared by Save, drag-out, and the quality preview)

    /// The full-resolution, export-ready image for a crop: rotate → flip → crop → resize-to-output
    /// → sharpen → RGB → grayscale → sepia. These are the exact pixels Save/Drag encode, and what
    /// the quality preview encodes then decodes back. Returns nil with no source image.
    ///
    /// Rotation and flip come FIRST because the crop rect is normalized against the *displayed*
    /// image: the canvas fits `processedDisplayImage()` (already rotated and flipped) and hands
    /// that rect to the crop overlay, so the selection the user drags is in rotated/flipped space.
    /// Cropping first would cut a different region than the one on screen and — under an arbitrary
    /// angle — rotate that crop into a larger bounding box whose corners are empty (the
    /// transparent wedges that exported as white corners).
    func exportImage(crop: CGRect) -> CGImage? {
        guard let source = sourceImage else { return nil }
        var img = source
        if rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: rotationAngle) ?? img
        }
        if flipHorizontal || flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: flipHorizontal,
                                           vertical: flipVertical) ?? img
        }
        // The space the crop rect is measured against, captured before the crop consumes it.
        let base = CGSize(width: img.width, height: img.height)
        img = ImageProcessor.cropImage(img, to: crop) ?? img
        img = resizedToOutput(img, base: base, crop: crop)
        if sharpenAmount > 0 {
            img = ImageProcessor.sharpenImage(img, amount: sharpenAmount) ?? img
        }
        img = ImageProcessor.applyRGB(img, red: redMultiplier,
                                      green: greenMultiplier, blue: blueMultiplier) ?? img
        if grayscaleAmount > 0 {
            img = ImageProcessor.applyGrayscale(img, amount: grayscaleAmount) ?? img
        }
        if sepiaAmount > 0 {
            img = ImageProcessor.applySepia(img, amount: sepiaAmount) ?? img
        }
        return img
    }

    /// Size the cropped image to the exact dimensions shown in the size readout: the crop's share
    /// of `base` (the rotated/flipped image the selection was drawn on) times the scale factor.
    /// Resizing to that explicit target corrects the sub-pixel drift integer cropping + a float
    /// scale factor would otherwise leave, so a locked 1000:300 lands on exactly 1000×300.
    /// `base` is the same space the readout measures, so file dimensions match it under rotation
    /// too — see `cropBaseSize`.
    private func resizedToOutput(_ img: CGImage, base: CGSize, crop: CGRect) -> CGImage {
        let target = ViewGeometry.outputPixelSize(sourceWidth: Int(base.width),
                                                  sourceHeight: Int(base.height),
                                                  crop: crop, scale: scaleFactor)
        guard img.width != target.width || img.height != target.height else { return img }
        return ImageProcessor.resize(img, toWidth: target.width, height: target.height) ?? img
    }

    /// The pixel size of the image the normalized crop rect is measured against — the source with
    /// rotation and flip applied, i.e. exactly what the canvas displays and the crop overlay sits
    /// on. The size readout and the export pipeline both measure the crop against this, so the
    /// readout matches the saved file at any rotation. (Effects never change dimensions, so the
    /// memoized display render is a safe source for it.) Nil with no image loaded.
    var cropBaseSize: CGSize? {
        processedDisplayImage().map { CGSize(width: $0.width, height: $0.height) }
    }

    /// Metadata to embed on export, honoring the include/strip toggle.
    var exportMetadata: [String: Any] { includeMetadata ? sourceMetadata : [:] }

    /// The JPEG target byte budget when a valid Max KB is set (JPEG only), else nil.
    var targetByteBudget: Int? {
        guard exportFormat == .jpeg, let kb = Int(targetFileSizeKB), kb > 0 else { return nil }
        return kb * 1024
    }

    /// Encode the export-ready image to the chosen format/quality/target size. Returns nil with no
    /// source image; throws on encode failure or an unreachable target size.
    func encodedExportData(crop: CGRect) throws -> Data? {
        guard let img = exportImage(crop: crop) else { return nil }
        if let budget = targetByteBudget {
            return try ImageExporter.encodeJPEGToTargetSize(img, targetBytes: budget,
                                                            metadata: exportMetadata)
        }
        return try ImageExporter.encode(img, format: exportFormat,
                                        quality: jpegQuality, metadata: exportMetadata)
    }

    /// The full save flow (encode → save panel), shared by the export bar's Save… button and the
    /// File ▸ Save… (⌘S) menu command so both behave identically.
    func performSave(crop: CGRect) {
        guard sourceImage != nil, !isExporting else { return }
        isExporting = true
        exportError = nil

        Task { @MainActor in
            defer { isExporting = false }
            do {
                guard let data = try encodedExportData(crop: crop) else { return }
                SavePanelHandler.save(data: data, format: exportFormat)
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

    // MARK: - Undo (image replacement)

    // The window's UndoManager and a reader for the live crop rect, both wired by ContentView —
    // AppModel can't reach either itself (the undo manager belongs to the window; the crop lives
    // in the separate CropState). Absent in unit tests, where the registration is a no-op.
    weak var undoManager: UndoManager?
    var currentCropRect: (() -> CGRect)?

    // Set by an undo restore just before `imageGeneration` bumps; ContentView's generation
    // observer applies it to the crop selection (instead of the full-frame reset) and clears it.
    var pendingCropRect: CGRect?

    /// Everything `loadImage` destroys: the source, its metadata, the transform/effect settings,
    /// and the crop selection.
    private struct EditState {
        var image: CGImage
        var metadata: [String: Any]
        var rotation: Double, flipH: Bool, flipV: Bool, scale: Double
        var sharpen: Double, grayscale: Double, sepia: Double
        var red: Double, green: Double, blue: Double
        var crop: CGRect?
    }

    private func captureEditState() -> EditState? {
        guard let img = sourceImage else { return nil }
        return EditState(image: img, metadata: sourceMetadata,
                         rotation: rotationAngle, flipH: flipHorizontal, flipV: flipVertical,
                         scale: scaleFactor, sharpen: sharpenAmount, grayscale: grayscaleAmount,
                         sepia: sepiaAmount, red: redMultiplier, green: greenMultiplier,
                         blue: blueMultiplier, crop: currentCropRect?())
    }

    /// Registers an undo (Edit ▸ Undo Replace Image, ⌘Z) that restores the pre-replacement
    /// session. Called by `loadImage` only when an image is already open.
    private func registerReplaceImageUndo() {
        guard let snapshot = captureEditState() else { return }
        undoManager?.registerUndo(withTarget: self) { model in
            Task { @MainActor in
                // Re-registering from inside the handler is the standard UndoManager pattern:
                // while undoing, this registration lands on the redo stack (and vice versa).
                model.registerReplaceImageUndo()
                model.restore(snapshot)
            }
        }
        undoManager?.setActionName("Replace Image")
    }

    private func restore(_ s: EditState) {
        sourceImage = s.image
        sourceMetadata = s.metadata
        rotationAngle = s.rotation
        flipHorizontal = s.flipH
        flipVertical = s.flipV
        scaleFactor = s.scale
        sharpenAmount = s.sharpen
        grayscaleAmount = s.grayscale
        sepiaAmount = s.sepia
        redMultiplier = s.red
        greenMultiplier = s.green
        blueMultiplier = s.blue
        cleanPreview = false
        pendingCropRect = s.crop
        imageGeneration += 1   // views reset for the restored image; crop comes from pendingCropRect
    }

    // MARK: - Aspect ratios

    /// Apply a saved ratio and turn the lock on.
    func applyRatio(_ r: Ratio) {
        aspectW = r.w
        aspectH = r.h
        aspectLocked = true
    }

    /// Save the current W:H to the recall list (ignoring invalid or duplicate ratios).
    func saveCurrentRatio() {
        guard aspectW > 0, aspectH > 0 else { return }
        let r = Ratio(w: aspectW, h: aspectH)
        if !savedRatios.contains(where: { abs($0.value - r.value) < 0.0001 }) {
            savedRatios.append(r)
        }
    }

    func removeRatio(_ r: Ratio) {
        savedRatios.removeAll { $0 == r }
    }

    /// True when the current W:H is valid and not already in the saved list.
    var canSaveCurrentRatio: Bool {
        guard aspectW > 0, aspectH > 0 else { return false }
        let v = aspectW / aspectH
        return !savedRatios.contains { abs($0.value - v) < 0.0001 }
    }

    private func persistSavedRatios() {
        if let data = try? JSONEncoder().encode(savedRatios) {
            UserDefaults.standard.set(data, forKey: savedRatiosKey)
        }
    }

    private func loadSavedRatios() {
        guard let data = UserDefaults.standard.data(forKey: savedRatiosKey),
              let decoded = try? JSONDecoder().decode([Ratio].self, from: data) else { return }
        savedRatios = decoded
    }
}

/// The live crop selection: a normalized rect (0...1) with origin at the image's top-left.
/// Kept in its own observable, separate from `AppModel`, so the high-frequency drag updates
/// only re-render the canvas and the px-dimensions readout — not the toolbar, export bar, or
/// effects, none of which read the crop in their layout. See decisions.md (2026-06-17).
@MainActor
final class CropState: ObservableObject {
    @Published var rect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)

    // True only while the user is actively dragging the crop selection/handles. The live
    // output-size readout watches this so it can show a cheap `Text` during the drag (instead of
    // an NSTextField-backed editable `TextField`, whose ~100×/sec reconciliation is what made the
    // drag stutter) and swap back to the editable fields the instant the drag ends. See
    // known-issues.md / decisions.md (2026-06-17, crop-drag stutter — TextField bridge cost).
    @Published var isDragging: Bool = false
}

/// A saved width:height aspect ratio the user can recall.
struct Ratio: Codable, Identifiable, Equatable {
    var w: Double
    var h: Double

    var id: String { "\(w):\(h)" }
    var value: Double { h == 0 ? 0 : w / h }

    /// Display label, e.g. "4:3" (drops trailing ".0" on whole numbers).
    var label: String {
        func fmt(_ d: Double) -> String {
            d == d.rounded() ? String(Int(d)) : String(format: "%g", d)
        }
        return "\(fmt(w)):\(fmt(h))"
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png  = "PNG"
    case tiff = "TIFF"
    case gif  = "GIF"
    case webp = "WebP"
    case avif = "AVIF"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png:  return "png"
        case .tiff: return "tiff"
        case .gif:  return "gif"
        case .webp: return "webp"
        case .avif: return "avif"
        }
    }

    /// The uniform type for this format — the single source for the save panel's allowed type,
    /// the CGImageDestination type identifier, and the drag-out file-promise type.
    var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png:  return .png
        case .tiff: return .tiff
        case .gif:  return .gif
        case .webp: return .webP
        case .avif: return ExportFormat.avifType
        }
    }

    /// `public.avif`, resolved by identifier (the static `UTType.avif` is macOS 14+, but our
    /// floor is 13). The `?? .image` fallback never triggers in practice: AVIF is only ever
    /// offered where the OS can encode it (see `available`), and those systems register the type.
    static let avifType = UTType("public.avif") ?? .image

    /// True for the lossy formats whose compression is driven by the shared quality slider.
    var isQualityControlled: Bool {
        self == .jpeg || self == .webp || self == .avif
    }

    /// The formats this OS can actually encode. AVIF encoding requires a newer macOS, so it's
    /// hidden where ImageIO has no AVIF encoder — keeping the macOS 13 deployment floor intact.
    /// JPEG/PNG/TIFF/GIF always go through ImageIO; WebP through the bundled libwebp.
    static let available: [ExportFormat] = {
        let encodable = Set((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? [])
        return allCases.filter { fmt in
            switch fmt {
            case .avif: return encodable.contains("public.avif")
            default:    return true
            }
        }
    }()
}
