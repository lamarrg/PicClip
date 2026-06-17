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
