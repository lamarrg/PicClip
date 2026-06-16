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
    @Published var desaturate: Bool = false

    // Export
    @Published var exportFormat: ExportFormat = .jpeg
    @Published var jpegQuality: Double = 0.85
    @Published var targetFileSizeKB: String = ""   // empty = no limit

    func loadImage(_ cgImage: CGImage, metadata: [String: Any] = [:]) {
        sourceImage = cgImage
        sourceMetadata = metadata
        cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        rotationAngle = 0
        flipHorizontal = false
        flipVertical = false
        scaleFactor = 1.0
        sharpenAmount = 0
        desaturate = false
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png  = "PNG"
    case tiff = "TIFF"
    case gif  = "GIF"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png:  return "png"
        case .tiff: return "tiff"
        case .gif:  return "gif"
        }
    }
}
