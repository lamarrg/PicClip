import CoreGraphics
import Foundation

@MainActor
final class AppModel: ObservableObject {
    // Source
    @Published var sourceImage: CGImage?
    @Published var sourceMetadata: [String: Any] = [:]

    // Crop — normalized rect (0...1), origin at top-left of image
    @Published var cropRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)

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

    // UI state — effects controls live in a floating window when true, docked otherwise
    @Published var effectsDetached: Bool = false

    // UI state — when true the canvas shows the clean cropped result (crop overlay hidden)
    @Published var cleanPreview: Bool = false

    func loadImage(_ cgImage: CGImage, metadata: [String: Any] = [:]) {
        sourceImage = cgImage
        sourceMetadata = metadata
        cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        rotationAngle = 0
        flipHorizontal = false
        flipVertical = false
        scaleFactor = 1.0
        cleanPreview = false
        resetEffects()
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
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png  = "PNG"
    case tiff = "TIFF"
    case gif  = "GIF"
    case webp = "WebP"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png:  return "png"
        case .tiff: return "tiff"
        case .gif:  return "gif"
        case .webp: return "webp"
        }
    }
}
